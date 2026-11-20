-- Dalil Store (API.md §7): settings, currencies and shared helpers.
--
-- Money is integer minor units (`*_minor bigint`) + an ISO-4217 currency, exactly like the Vapor
-- server and the wire contract (JOD has 3 decimals: 2.500 JOD = 2500). Never floating point.
--
-- Errors: Store functions raise through private.raise_api(code, reason), which sets SQLSTATE
-- `PT<http status>` (PostgREST turns it into that HTTP status), `message` = the human-readable
-- reason and `hint` = the API.md error code (validation_failed, conflict, ...). Edge Functions map
-- that to the wire shape { error: true, code: hint, reason: message }.

begin;

-- ---------------------------------------------------------------------------------------------
-- private.store_settings: one row. The payment provider is the single source of truth for both
-- SQL (checkout gating, refunds) and the Edge Functions (they read it through store_config()).
-- Production default is `disabled` (API.md §7.4); the local seed switches it to `mock`.
-- Change it with: update private.store_settings set payment_provider = 'mock';
-- ---------------------------------------------------------------------------------------------
create table if not exists private.store_settings (
  id                    boolean primary key default true
                          constraint store_settings_singleton check (id),
  -- Implemented providers only (server PaymentProviders.implemented). Adding Tap / HyperPay is a
  -- new migration widening this check plus one provider file in supabase/functions/_shared.
  payment_provider      text not null default 'disabled'
                          constraint store_settings_payment_provider_check check (payment_provider in ('disabled', 'mock')),
  -- ORDER_PAYMENT_TIMEOUT_MINUTES: unpaid orders older than this are cancelled, stock restored.
  order_payment_timeout interval not null default interval '30 minutes'
                          constraint store_settings_timeout_check check (order_payment_timeout > interval '0'),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);
comment on table private.store_settings is 'Store configuration singleton (payment provider, unpaid-order timeout).';

insert into private.store_settings (id) values (true) on conflict (id) do nothing;

alter table private.store_settings enable row level security;
revoke all on private.store_settings from public, anon, authenticated;

drop trigger if exists store_settings_set_updated_at on private.store_settings;
create trigger store_settings_set_updated_at
  before update on private.store_settings
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- public.store_currencies: the currencies sellers may list in (StorePolicy.shippingFeePerSeller)
-- with the flat shipping fee charged once per seller whose slice has physical goods.
-- Reference rows live here (not in the seed) because checkout depends on them.
-- ---------------------------------------------------------------------------------------------
create table if not exists public.store_currencies (
  code               text primary key
                       constraint store_currencies_code_check check (code ~ '^[A-Z]{3}$'),
  minor_unit_digits  smallint not null
                       constraint store_currencies_digits_check check (minor_unit_digits between 0 and 3),
  shipping_fee_minor bigint not null
                       constraint store_currencies_shipping_check check (shipping_fee_minor >= 0),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
comment on table public.store_currencies is 'Store currencies and flat per-seller shipping fee (minor units). Read-only for clients.';

insert into public.store_currencies (code, minor_unit_digits, shipping_fee_minor) values
  ('JOD', 3, 2500),  -- 2.500 JOD
  ('USD', 2, 350),   -- 3.50 USD
  ('EUR', 2, 350)    -- 3.50 EUR
on conflict (code) do nothing;

drop trigger if exists store_currencies_set_updated_at on public.store_currencies;
create trigger store_currencies_set_updated_at
  before update on public.store_currencies
  for each row execute function private.set_updated_at();

alter table public.store_currencies enable row level security;
revoke all on public.store_currencies from anon, authenticated;
grant select on public.store_currencies to anon, authenticated;
grant all on public.store_currencies to service_role;

drop policy if exists store_currencies_select on public.store_currencies;
create policy store_currencies_select on public.store_currencies
  for select to anon, authenticated using (true);

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------

-- Raises an API error. SQLSTATE PTnnn -> HTTP nnn in PostgREST; hint = API.md error code.
create or replace function private.raise_api(p_code text, p_reason text)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_state text := case p_code
    when 'bad_request'       then 'PT400'
    when 'unauthorized'      then 'PT401'
    when 'payment_failed'    then 'PT402'
    when 'forbidden'         then 'PT403'
    when 'not_found'         then 'PT404'
    when 'conflict'          then 'PT409'
    when 'validation_failed' then 'PT422'
    when 'unavailable'       then 'PT503'
    else 'PT500'
  end;
begin
  raise exception using errcode = v_state, message = p_reason,
    hint = case when v_state = 'PT500' then 'internal' else p_code end;
end;
$$;
revoke execute on function private.raise_api(text, text) from public;
-- Harmless (it only raises) and needed by validation triggers that run as the calling role.
grant execute on function private.raise_api(text, text) to anon, authenticated, service_role;

-- ISO-8601 UTC timestamp as API.md §0 writes it (`2026-11-03T10:15:00Z`).
create or replace function private.iso(p_ts timestamptz)
returns text
language sql
stable
set search_path = ''
as $$
  select pg_catalog.to_char(p_ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
$$;
revoke execute on function private.iso(timestamptz) from public;

-- The active payment provider id.
create or replace function private.payment_provider()
returns text
language sql
stable
set search_path = ''
as $$
  select s.payment_provider from private.store_settings s where s.id
$$;
revoke execute on function private.payment_provider() from public;

-- StorePolicy.normalized(Address): trims every field, enforces lengths, ISO-3166 alpha-2 country.
-- Returns the normalised API.md `Address` object (optional fields omitted when empty).
create or replace function private.normalize_address(p_address jsonb)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_full    text;
  v_phone   text;
  v_line1   text;
  v_line2   text;
  v_city    text;
  v_country text;
  v_postal  text;
begin
  if p_address is null or pg_catalog.jsonb_typeof(p_address) = 'null' then
    return null;
  end if;
  if pg_catalog.jsonb_typeof(p_address) <> 'object' then
    perform private.raise_api('validation_failed', 'shippingAddress must be an object.');
  end if;

  v_full    := pg_catalog.btrim(coalesce(p_address ->> 'fullName', ''));
  v_phone   := pg_catalog.btrim(coalesce(p_address ->> 'phone', ''));
  v_line1   := pg_catalog.btrim(coalesce(p_address ->> 'line1', ''));
  v_line2   := nullif(pg_catalog.btrim(coalesce(p_address ->> 'line2', '')), '');
  v_city    := pg_catalog.btrim(coalesce(p_address ->> 'city', ''));
  v_country := pg_catalog.upper(pg_catalog.btrim(coalesce(p_address ->> 'country', '')));
  v_postal  := nullif(pg_catalog.btrim(coalesce(p_address ->> 'postalCode', '')), '');

  if v_full = '' or pg_catalog.char_length(v_full) > 100 then
    perform private.raise_api('validation_failed', 'shippingAddress.fullName is required (max 100 characters).');
  end if;
  if v_phone = '' or pg_catalog.char_length(v_phone) > 30 then
    perform private.raise_api('validation_failed', 'shippingAddress.phone is required (max 30 characters).');
  end if;
  if v_line1 = '' or pg_catalog.char_length(v_line1) > 200 then
    perform private.raise_api('validation_failed', 'shippingAddress.line1 is required (max 200 characters).');
  end if;
  if pg_catalog.char_length(v_line2) > 200 then
    perform private.raise_api('validation_failed', 'shippingAddress.line2 must be at most 200 characters.');
  end if;
  if v_city = '' or pg_catalog.char_length(v_city) > 100 then
    perform private.raise_api('validation_failed', 'shippingAddress.city is required (max 100 characters).');
  end if;
  if v_country !~ '^[A-Z]{2}$' then
    perform private.raise_api('validation_failed', 'shippingAddress.country must be an ISO-3166 alpha-2 code, e.g. JO.');
  end if;
  if pg_catalog.char_length(v_postal) > 20 then
    perform private.raise_api('validation_failed', 'shippingAddress.postalCode must be at most 20 characters.');
  end if;

  return pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
    'fullName', v_full, 'phone', v_phone, 'line1', v_line1, 'line2', v_line2,
    'city', v_city, 'country', v_country, 'postalCode', v_postal
  ));
end;
$$;
revoke execute on function private.normalize_address(jsonb) from public;

-- ---------------------------------------------------------------------------------------------
-- GET /store/config (API.md §7.2). Public.
-- ---------------------------------------------------------------------------------------------
create or replace function public.store_config()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'checkoutEnabled', s.payment_provider <> 'disabled',
    'paymentProvider', s.payment_provider,
    'currencies', coalesce(
      (select pg_catalog.jsonb_agg(c.code order by c.code) from public.store_currencies c), '[]'::jsonb)
  )
  from private.store_settings s
  where s.id
$$;
revoke execute on function public.store_config() from public, anon, authenticated;
grant execute on function public.store_config() to anon, authenticated, service_role;

commit;
