-- Dalil Store: StoreKit 2 digital entitlements (API.md §7.5).
--
--   entitlements                    one row per originalTransactionId (renewals update the row)
--   private.app_store_transactions  every verified transaction seen (unique transaction_id)
--   private.app_store_notifications App Store Server Notifications v2 log (unique notificationUUID)
--
-- The JWS is verified in the `apple-entitlements` / `app-store-notifications` Edge Functions
-- (x5c chain to Apple Root CA - G3, ES256, bundle id, environment); they then call these RPCs with
-- the service role and the decoded fields. Clients only read their own entitlements.
--   GET /me/entitlements  -> select * from active_entitlements
--   Product.isOwned       -> computed field public.is_owned(products) (select=*,is_owned)

begin;

create table if not exists public.entitlements (
  id                      uuid primary key default gen_random_uuid(),
  user_id                 uuid not null references public.profiles (id) on delete cascade,
  product_id              uuid not null references public.products (id) on delete restrict,
  app_store_product_id    text not null,
  original_transaction_id text not null constraint entitlements_original_transaction_id_key unique,
  transaction_id          text not null,
  -- Original purchase date (first purchase of a subscription).
  purchased_at            timestamptz not null,
  -- Purchase date of the newest transaction seen; older transactions never overwrite newer state.
  latest_purchase_at      timestamptz not null,
  expires_at              timestamptz,
  revoked_at              timestamptz,
  environment             text not null
                            constraint entitlements_environment_check check (
                              environment in ('Production', 'Sandbox', 'Xcode', 'LocalTesting')),
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now()
);

comment on table public.entitlements is 'Verified StoreKit 2 purchases of Dalil digital products. Written only by the service role.';

create index if not exists entitlements_user_product_idx on public.entitlements (user_id, product_id);
create index if not exists entitlements_product_id_idx on public.entitlements (product_id);

drop trigger if exists entitlements_set_updated_at on public.entitlements;
create trigger entitlements_set_updated_at
  before update on public.entitlements
  for each row execute function private.set_updated_at();

alter table public.entitlements enable row level security;
revoke all on public.entitlements from anon, authenticated;
grant all on public.entitlements to service_role;
grant select on public.entitlements to authenticated;

drop policy if exists entitlements_select_own on public.entitlements;
create policy entitlements_select_own on public.entitlements
  for select to authenticated using (user_id = (select auth.uid()));

-- Only non-revoked, non-expired entitlements unlock content (GET /me/entitlements).
create or replace view public.active_entitlements
with (security_invoker = true)
as
  select e.id, e.user_id, e.product_id, e.app_store_product_id, e.original_transaction_id,
         e.purchased_at, e.expires_at, e.environment
  from public.entitlements e
  where e.revoked_at is null and (e.expires_at is null or e.expires_at > now());

revoke all on public.active_entitlements from anon, authenticated;
grant select on public.active_entitlements to authenticated, service_role;

-- Product.isOwned for the caller (false when signed out). Runs as the caller (RLS applies).
create or replace function public.is_owned(p_product public.products)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_product.kind = 'digital' and exists (
    select 1 from public.entitlements e
    where e.user_id = (select auth.uid())
      and e.product_id = p_product.id
      and e.revoked_at is null
      and (e.expires_at is null or e.expires_at > now()))
$$;
revoke execute on function public.is_owned(public.products) from public, anon, authenticated;
grant execute on function public.is_owned(public.products) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Logs (internal)
-- ---------------------------------------------------------------------------------------------
create table if not exists private.app_store_transactions (
  id                      uuid primary key default gen_random_uuid(),
  transaction_id          text not null constraint app_store_transactions_transaction_id_key unique,
  original_transaction_id text not null,
  -- Who posted it (client) or the matched owner (notification). Kept after account deletion.
  user_id                 uuid references public.profiles (id) on delete set null,
  app_store_product_id    text not null,
  environment             text not null,
  purchase_date           timestamptz not null,
  expires_date            timestamptz,
  revocation_date         timestamptz,
  source                  text not null
                            constraint app_store_transactions_source_check check (source in ('client', 'notification')),
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now()
);
create index if not exists app_store_transactions_original_idx on private.app_store_transactions (original_transaction_id);
create index if not exists app_store_transactions_user_id_idx on private.app_store_transactions (user_id) where user_id is not null;

create table if not exists private.app_store_notifications (
  id                      uuid primary key default gen_random_uuid(),
  notification_uuid       text not null constraint app_store_notifications_uuid_key unique,
  notification_type       text not null,
  subtype                 text,
  original_transaction_id text,
  outcome                 text not null default 'received',
  payload                 jsonb not null,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now()
);
create index if not exists app_store_notifications_original_idx
  on private.app_store_notifications (original_transaction_id) where original_transaction_id is not null;

alter table private.app_store_transactions enable row level security;
alter table private.app_store_notifications enable row level security;
revoke all on private.app_store_transactions, private.app_store_notifications from public, anon, authenticated;

drop trigger if exists app_store_transactions_set_updated_at on private.app_store_transactions;
create trigger app_store_transactions_set_updated_at
  before update on private.app_store_transactions
  for each row execute function private.set_updated_at();

drop trigger if exists app_store_notifications_set_updated_at on private.app_store_notifications;
create trigger app_store_notifications_set_updated_at
  before update on private.app_store_notifications
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- Internals
-- ---------------------------------------------------------------------------------------------

-- [Entitlement] JSON (API.md) of a user's active entitlements, newest first.
create or replace function private.active_entitlements_json(p_user_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
           'productId', e.product_id,
           'appStoreProductId', e.app_store_product_id,
           'originalTransactionId', e.original_transaction_id,
           'purchasedAt', private.iso(e.purchased_at),
           'expiresAt', private.iso(e.expires_at)))
         order by e.purchased_at desc, e.id desc), '[]'::jsonb)
  from public.entitlements e
  where e.user_id = p_user_id and e.revoked_at is null and (e.expires_at is null or e.expires_at > now())
$$;
revoke execute on function private.active_entitlements_json(uuid) from public;

-- Logs a verified transaction (idempotent per transaction_id).
-- p_tx keys: originalTransactionId, transactionId, productId, purchaseDate, originalPurchaseDate,
-- expiresDate, revocationDate, appAccountToken, environment (dates as ISO-8601 strings).
create or replace function private.log_app_store_transaction(p_user_id uuid, p_tx jsonb, p_source text)
returns void
language sql
set search_path = ''
as $$
  insert into private.app_store_transactions (
    transaction_id, original_transaction_id, user_id, app_store_product_id, environment,
    purchase_date, expires_date, revocation_date, source)
  values (
    p_tx ->> 'transactionId', p_tx ->> 'originalTransactionId', p_user_id, p_tx ->> 'productId',
    p_tx ->> 'environment', (p_tx ->> 'purchaseDate')::timestamptz, (p_tx ->> 'expiresDate')::timestamptz,
    (p_tx ->> 'revocationDate')::timestamptz, p_source)
  on conflict (transaction_id) do nothing
$$;
revoke execute on function private.log_app_store_transaction(uuid, jsonb, text) from public;

-- EntitlementService.grant: idempotent per originalTransactionId. Re-posting the same (or an older)
-- transaction changes nothing; a newer renewal / revocation updates the row. Returns the owner's
-- user id after the write (another user's id = the purchase belongs to someone else).
create or replace function private.upsert_entitlement(p_user_id uuid, p_tx jsonb)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_product_id uuid;
  v_owner      uuid;
begin
  select p.id into v_product_id from public.products p
  where p.app_store_product_id = p_tx ->> 'productId' and p.kind = 'digital' and p.is_active;
  if v_product_id is null then
    perform private.raise_api('validation_failed',
      pg_catalog.format('Unknown App Store product ''%s''.', p_tx ->> 'productId'));
  end if;

  insert into public.entitlements as e (
    user_id, product_id, app_store_product_id, original_transaction_id, transaction_id,
    purchased_at, latest_purchase_at, expires_at, revoked_at, environment)
  values (
    p_user_id, v_product_id, p_tx ->> 'productId', p_tx ->> 'originalTransactionId', p_tx ->> 'transactionId',
    coalesce((p_tx ->> 'originalPurchaseDate')::timestamptz, (p_tx ->> 'purchaseDate')::timestamptz),
    (p_tx ->> 'purchaseDate')::timestamptz, (p_tx ->> 'expiresDate')::timestamptz,
    (p_tx ->> 'revocationDate')::timestamptz, p_tx ->> 'environment')
  on conflict (original_transaction_id) do update set
    product_id = excluded.product_id,
    app_store_product_id = excluded.app_store_product_id,
    transaction_id = excluded.transaction_id,
    latest_purchase_at = excluded.latest_purchase_at,
    expires_at = excluded.expires_at,
    revoked_at = excluded.revoked_at,
    environment = excluded.environment
  where e.user_id = excluded.user_id
    and excluded.latest_purchase_at >= e.latest_purchase_at
  returning e.user_id into v_owner;

  if v_owner is null then
    select e.user_id into v_owner from public.entitlements e
    where e.original_transaction_id = p_tx ->> 'originalTransactionId';
  end if;
  return v_owner;
end;
$$;
revoke execute on function private.upsert_entitlement(uuid, jsonb) from public;

-- ---------------------------------------------------------------------------------------------
-- Service-role RPCs
-- ---------------------------------------------------------------------------------------------

-- POST /me/entitlements/apple after the Edge Function verified the JWS. Returns the caller's
-- active [Entitlement]. 403 appAccountToken is another user, 409 linked to another account,
-- 422 unknown / inactive product id.
create or replace function public.store_grant_apple_entitlement(p_user_id uuid, p_transaction jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_token text := nullif(p_transaction ->> 'appAccountToken', '');
  v_owner uuid;
begin
  if p_user_id is null or not exists (select 1 from public.profiles p where p.id = p_user_id) then
    perform private.raise_api('unauthorized', 'Sign in first.');
  end if;
  if coalesce(p_transaction ->> 'originalTransactionId', '') = '' or coalesce(p_transaction ->> 'transactionId', '') = ''
     or coalesce(p_transaction ->> 'productId', '') = '' or coalesce(p_transaction ->> 'purchaseDate', '') = '' then
    perform private.raise_api('validation_failed', 'signedTransaction failed verification (MISSING_FIELDS).');
  end if;
  if v_token is not null and pg_catalog.lower(v_token) <> p_user_id::text then
    perform private.raise_api('forbidden', 'This purchase was made by another Dalil account.');
  end if;

  v_owner := private.upsert_entitlement(p_user_id, p_transaction);
  if v_owner is distinct from p_user_id then
    perform private.raise_api('conflict', 'This purchase is already linked to another Dalil account.');
  end if;
  perform private.log_app_store_transaction(p_user_id, p_transaction, 'client');
  return private.active_entitlements_json(p_user_id);
end;
$$;

-- App Store Server Notifications v2, after the Edge Function verified signedPayload and the
-- embedded signedTransactionInfo. Idempotent per notificationUUID. Returns { duplicate, outcome }.
--   REFUND / REVOKE      -> revoke the entitlement (any transaction of it)
--   REFUND_REVERSED      -> un-revoke
--   anything else with a transaction (DID_RENEW, SUBSCRIBED, EXPIRED, ...) -> newer-wins upsert
-- A transaction with no entitlement yet is granted when its appAccountToken is a Dalil user.
create or replace function public.store_apply_app_store_notification(
  p_notification_uuid text, p_type text, p_subtype text, p_transaction jsonb, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_log_id   uuid;
  v_original text := nullif(p_transaction ->> 'originalTransactionId', '');
  v_owner    uuid;
  v_token    uuid;
  v_outcome  text;
begin
  if p_notification_uuid is null or pg_catalog.btrim(p_notification_uuid) = '' then
    perform private.raise_api('bad_request', 'notificationUUID is required.');
  end if;

  insert into private.app_store_notifications (notification_uuid, notification_type, subtype, original_transaction_id, payload)
  values (p_notification_uuid, coalesce(p_type, ''), p_subtype, v_original, coalesce(p_payload, '{}'::jsonb))
  on conflict (notification_uuid) do nothing
  returning id into v_log_id;
  if v_log_id is null then
    return pg_catalog.jsonb_build_object('duplicate', true, 'outcome', 'duplicate');
  end if;

  if v_original is null then
    v_outcome := 'ignored';
  else
    select e.user_id into v_owner from public.entitlements e where e.original_transaction_id = v_original;
    if v_owner is null then
      begin
        v_token := nullif(p_transaction ->> 'appAccountToken', '')::uuid;
      exception when invalid_text_representation then
        v_token := null;
      end;
      if v_token is not null and exists (select 1 from public.profiles p where p.id = v_token) then
        v_owner := v_token;
      end if;
    end if;

    if v_owner is null then
      v_outcome := 'unmatched';
    elsif p_type in ('REFUND', 'REVOKE') then
      update public.entitlements
      set revoked_at = coalesce((p_transaction ->> 'revocationDate')::timestamptz, now())
      where original_transaction_id = v_original and revoked_at is null;
      v_outcome := case when found then 'revoked' else 'unchanged' end;
    elsif p_type = 'REFUND_REVERSED' then
      update public.entitlements set revoked_at = null
      where original_transaction_id = v_original and revoked_at is not null;
      v_outcome := case when found then 'restored' else 'unchanged' end;
    else
      begin
        perform private.upsert_entitlement(v_owner, p_transaction);
        v_outcome := 'applied';
      exception when sqlstate 'PT422' then
        v_outcome := 'unknown_product';
      end;
    end if;
    perform private.log_app_store_transaction(v_owner, p_transaction, 'notification');
  end if;

  update private.app_store_notifications set outcome = v_outcome where id = v_log_id;
  return pg_catalog.jsonb_build_object('duplicate', false, 'outcome', v_outcome);
end;
$$;

revoke execute on function public.store_grant_apple_entitlement(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.store_apply_app_store_notification(text, text, text, jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.store_grant_apple_entitlement(uuid, jsonb) to service_role;
grant execute on function public.store_apply_app_store_notification(text, text, text, jsonb, jsonb) to service_role;

commit;
