-- Dalil Store: seller hub RPCs (API.md §7.3) that need more than plain RLS.
--   GET   /me/seller/orders         -> public.seller_orders(p_status, p_limit, p_cursor)
--   PATCH /me/seller/orders/:id     -> public.seller_update_order(p_order_id, p_status, p_tracking_number)
--   GET   /me/seller/stats          -> public.seller_stats()
-- Profile and product CRUD are plain table access (seller_profiles / products migrations).
-- Every function checks `profiles.role = 'business'` in the database (403) and that the caller has
-- a seller profile (404 "Create your seller profile first").

begin;

-- The caller's seller profile id (403 not a Business account, 404 no profile yet).
create or replace function private.require_seller()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
declare
  v_uid       uuid := (select auth.uid());
  v_seller_id uuid;
begin
  if v_uid is null then
    perform private.raise_api('unauthorized', 'Sign in first.');
  end if;
  if coalesce((select p.role from public.profiles p where p.id = v_uid), '') <> 'business' then
    perform private.raise_api('forbidden', 'Only Business accounts can sell on Dalil.');
  end if;
  select sp.id into v_seller_id from public.seller_profiles sp where sp.user_id = v_uid;
  if not found then
    perform private.raise_api('not_found', 'Create your seller profile first.');
  end if;
  return v_seller_id;
end;
$$;
revoke execute on function private.require_seller() from public;

-- Page<SellerOrder>: { items: [SellerOrder], nextCursor: String? }, newest first, keyset on
-- (created_at desc, id desc). The cursor is opaque: pass back nextCursor unchanged.
create or replace function public.seller_orders(
  p_status text default null, p_limit integer default 20, p_cursor text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_seller_id uuid := private.require_seller();
  v_limit     integer := least(greatest(coalesce(p_limit, 20), 1), 50);
  v_status    text := nullif(pg_catalog.btrim(coalesce(p_status, '')), '');
  v_after_ts  timestamptz;
  v_after_id  uuid;
  v_ids       uuid[];
  v_items     jsonb;
  v_next      text;
begin
  if v_status is not null and v_status not in ('pendingPayment', 'paid', 'shipped', 'delivered', 'cancelled', 'refunded') then
    perform private.raise_api('bad_request', pg_catalog.format('Unknown status ''%s''.', v_status));
  end if;
  if p_cursor is not null and p_cursor <> '' then
    begin
      v_after_ts := pg_catalog.split_part(p_cursor, '_', 1)::timestamptz;
      v_after_id := pg_catalog.split_part(p_cursor, '_', 2)::uuid;
    exception when others then
      perform private.raise_api('bad_request', 'Invalid cursor.');
    end;
  end if;

  select pg_catalog.array_agg(s.id order by s.created_at desc, s.id desc)
    into v_ids
  from (
    select f.id, f.created_at
    from public.order_fulfillments f
    where f.seller_id = v_seller_id
      and (v_status is null or f.status = v_status)
      and (v_after_ts is null or (f.created_at, f.id) < (v_after_ts, v_after_id))
    order by f.created_at desc, f.id desc
    limit v_limit + 1
  ) s;

  v_ids := coalesce(v_ids, '{}');
  if pg_catalog.cardinality(v_ids) > v_limit then
    v_ids := v_ids[1:v_limit];
    select pg_catalog.to_char(f.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') || '_' || f.id::text
      into v_next
    from public.order_fulfillments f where f.id = v_ids[v_limit];
  end if;

  select coalesce(pg_catalog.jsonb_agg(private.seller_order_json(t.id) order by t.ord), '[]'::jsonb)
    into v_items
  from pg_catalog.unnest(v_ids) with ordinality as t(id, ord);

  return pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object('items', v_items, 'nextCursor', v_next));
end;
$$;
revoke execute on function public.seller_orders(text, integer, text) from public, anon, authenticated;
grant execute on function public.seller_orders(text, integer, text) to authenticated;

-- PATCH /me/seller/orders/:orderId { status: shipped | delivered | cancelled, trackingNumber? }.
-- 404 no slice of this seller, 409 disallowed transition, 422 other status values. Cancelling a
-- paid slice records a refund (settled at once for `mock`, later by settle-refunds otherwise);
-- repeating `cancelled` retries a pending mock refund. Returns the SellerOrder.
create or replace function public.seller_update_order(
  p_order_id uuid, p_status text, p_tracking_number text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_seller_id uuid := private.require_seller();
  v_slice_id  uuid;
begin
  if p_status is null or p_status not in ('shipped', 'delivered', 'cancelled') then
    perform private.raise_api('validation_failed', 'status must be one of shipped, delivered, cancelled.');
  end if;
  if p_order_id is null then
    perform private.raise_api('not_found', 'Order not found.');
  end if;
  v_slice_id := private.update_slice(p_order_id, v_seller_id, p_status, p_tracking_number);
  perform private.settle_inline_refund(v_slice_id);
  return private.seller_order_json(v_slice_id);
end;
$$;
revoke execute on function public.seller_update_order(uuid, text, text) from public, anon, authenticated;
grant execute on function public.seller_update_order(uuid, text, text) to authenticated;

-- GET /me/seller/stats. "This month" is the current calendar month in UTC; revenue counts the
-- seller's paid / shipped / delivered slices created in it, in the currency they earned most in
-- (JOD when none).
create or replace function public.seller_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_seller_id uuid := private.require_seller();
  v_active    integer;
  v_inactive  integer;
  v_open      integer;
  v_revenue   bigint;
  v_currency  text;
begin
  select pg_catalog.count(*) filter (where p.is_active), pg_catalog.count(*) filter (where not p.is_active)
    into v_active, v_inactive
  from public.products p where p.seller_id = v_seller_id;

  select pg_catalog.count(*) into v_open
  from public.order_fulfillments f
  where f.seller_id = v_seller_id and f.status in ('paid', 'shipped');

  select f.currency, pg_catalog.sum(f.subtotal_minor)::bigint
    into v_currency, v_revenue
  from public.order_fulfillments f
  where f.seller_id = v_seller_id
    and f.status in ('paid', 'shipped', 'delivered')
    and f.created_at >= (pg_catalog.date_trunc('month', now() at time zone 'UTC') at time zone 'UTC')
  group by f.currency
  order by 2 desc, 1
  limit 1;

  return pg_catalog.jsonb_build_object(
    'activeProducts', v_active,
    'inactiveProducts', v_inactive,
    'openOrders', v_open,
    'revenueThisMonthMinor', coalesce(v_revenue, 0),
    'currency', coalesce(v_currency, 'JOD')
  );
end;
$$;
revoke execute on function public.seller_stats() from public, anon, authenticated;
grant execute on function public.seller_stats() to authenticated;

commit;
