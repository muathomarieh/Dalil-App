-- Dalil Store: orders, their snapshotted items and the per-seller fulfillment slices (API.md §7.3/§7.4).
--
-- order_fulfillments is the API's `SellerOrder`: one row per (order, seller) with that seller's
-- subtotal, status, tracking number and refund. orders.status is the buyer-facing aggregate.
--
-- Clients never write these tables (select only, under RLS). Every change goes through the
-- security definer functions of the transitions / checkout / payments migrations. Guard triggers
-- enforce the state machine (OrderStateMachine) and the immutability of money columns for every
-- writer, including the service role.
--
-- History survives: orders are never deleted (children reference them ON DELETE RESTRICT);
-- buyer / seller / product references become NULL when an account or product goes.

begin;

-- ---------------------------------------------------------------------------------------------
-- Status vocabulary (API.md OrderStatus, RefundStatus) and allowed transitions.
-- ---------------------------------------------------------------------------------------------

-- Seller-driven slice transitions plus the payment transitions of the system.
create or replace function private.slice_transition_allowed(p_from text, p_to text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select (p_from, p_to) in (
    ('pendingPayment', 'paid'), ('pendingPayment', 'cancelled'),
    ('paid', 'shipped'), ('paid', 'delivered'), ('paid', 'cancelled'),
    ('shipped', 'delivered')
  )
$$;
revoke execute on function private.slice_transition_allowed(text, text) from public;
grant execute on function private.slice_transition_allowed(text, text) to authenticated, service_role;

-- Transitions the buyer-facing aggregate can make (OrderStateMachine.aggregate over the slices).
create or replace function private.order_transition_allowed(p_from text, p_to text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select (p_from, p_to) in (
    ('pendingPayment', 'paid'), ('pendingPayment', 'cancelled'),
    ('paid', 'shipped'), ('paid', 'delivered'), ('paid', 'cancelled'), ('paid', 'refunded'),
    ('shipped', 'delivered'),
    ('cancelled', 'refunded')
  )
$$;
revoke execute on function private.order_transition_allowed(text, text) from public;
grant execute on function private.order_transition_allowed(text, text) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- orders
-- ---------------------------------------------------------------------------------------------
create table if not exists public.orders (
  id               uuid primary key default gen_random_uuid(),
  -- Null once the buyer deleted their account (the order stays for the sellers, address redacted).
  buyer_id         uuid references public.profiles (id) on delete set null,
  status           text not null default 'pendingPayment'
                     constraint orders_status_check check (status in (
                       'pendingPayment', 'paid', 'shipped', 'delivered', 'cancelled', 'refunded')),
  subtotal_minor   bigint not null constraint orders_subtotal_check check (subtotal_minor > 0),
  shipping_minor   bigint not null constraint orders_shipping_check check (shipping_minor >= 0),
  total_minor      bigint not null,
  currency         text not null references public.store_currencies (code) on delete restrict,
  -- API.md Address snapshot (not an address book). Redacted to city + country on buyer deletion.
  shipping_address jsonb constraint orders_shipping_address_check check (
                     shipping_address is null or pg_catalog.jsonb_typeof(shipping_address) = 'object'),
  idempotency_key  text not null
                     constraint orders_idempotency_key_check check (char_length(idempotency_key) between 1 and 100),
  payment_provider text not null,
  payment_reference text,
  paid_at          timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint orders_total_is_sum check (total_minor = subtotal_minor + shipping_minor),
  constraint orders_buyer_idempotency_key unique (buyer_id, idempotency_key),
  constraint orders_payment_reference_key unique (payment_provider, payment_reference)
);

comment on table public.orders is 'Buyer orders (API.md Order). Status is the aggregate of order_fulfillments. Server-owned.';

create index if not exists orders_buyer_feed_idx on public.orders (buyer_id, created_at desc, id desc);
create index if not exists orders_pending_idx on public.orders (created_at, id) where status = 'pendingPayment';
create index if not exists orders_currency_idx on public.orders (currency);

-- ---------------------------------------------------------------------------------------------
-- order_items: one purchased line, snapshotted at checkout so product edits never change history.
-- ---------------------------------------------------------------------------------------------
create table if not exists public.order_items (
  id               uuid primary key default gen_random_uuid(),
  order_id         uuid not null references public.orders (id) on delete restrict,
  -- Null only after the product row was hard-deleted (seller account deletion).
  product_id       uuid references public.products (id) on delete set null,
  -- Null only after the seller profile was deleted.
  seller_id        uuid references public.seller_profiles (id) on delete set null,
  kind             text not null
                     constraint order_items_kind_check check (kind in ('physical', 'experience')),
  title            text not null,
  image_url        text,
  unit_price_minor bigint not null constraint order_items_unit_price_check check (unit_price_minor > 0),
  quantity         integer not null constraint order_items_quantity_check check (quantity > 0),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

comment on table public.order_items is 'Order lines snapshotted at checkout (API.md OrderItem). Never digital.';

create index if not exists order_items_order_seller_idx on public.order_items (order_id, seller_id);
create index if not exists order_items_product_id_idx on public.order_items (product_id) where product_id is not null;
create index if not exists order_items_seller_id_idx on public.order_items (seller_id) where seller_id is not null;

-- ---------------------------------------------------------------------------------------------
-- order_fulfillments: the SellerOrder slice.
-- ---------------------------------------------------------------------------------------------
create table if not exists public.order_fulfillments (
  id              uuid primary key default gen_random_uuid(),
  order_id        uuid not null references public.orders (id) on delete restrict,
  -- Null once the seller deleted their account.
  seller_id       uuid references public.seller_profiles (id) on delete set null,
  status          text not null default 'pendingPayment'
                    constraint order_fulfillments_status_check check (status in (
                      'pendingPayment', 'paid', 'shipped', 'delivered', 'cancelled')),
  subtotal_minor  bigint not null constraint order_fulfillments_subtotal_check check (subtotal_minor > 0),
  currency        text not null references public.store_currencies (code) on delete restrict,
  tracking_number text constraint order_fulfillments_tracking_check check (char_length(tracking_number) <= 100),
  -- `required` after a paid slice is cancelled, `refunded` once the provider returned the money.
  refund_status   text not null default 'none'
                    constraint order_fulfillments_refund_status_check check (refund_status in ('none', 'required', 'refunded')),
  -- Slice subtotal + its shipping share; 0 while refund_status = 'none'.
  refund_minor    bigint not null default 0
                    constraint order_fulfillments_refund_minor_check check (refund_minor >= 0),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint order_fulfillments_order_seller_key unique (order_id, seller_id),
  constraint order_fulfillments_refund_consistency check (
    (refund_status = 'none' and refund_minor = 0)
    or (refund_status <> 'none' and status = 'cancelled' and refund_minor > 0)
  )
);

comment on table public.order_fulfillments is 'Per-seller order slices (API.md SellerOrder). Server-owned.';

create index if not exists order_fulfillments_seller_feed_idx
  on public.order_fulfillments (seller_id, created_at desc, id desc);
create index if not exists order_fulfillments_seller_status_idx
  on public.order_fulfillments (seller_id, status, created_at desc, id desc);
create index if not exists order_fulfillments_refund_required_idx
  on public.order_fulfillments (order_id) where refund_status = 'required';
create index if not exists order_fulfillments_currency_idx on public.order_fulfillments (currency);

-- ---------------------------------------------------------------------------------------------
-- Guard triggers (state machine + immutability), for every writer.
-- ---------------------------------------------------------------------------------------------
create or replace function private.guard_order_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.id <> old.id
     or new.subtotal_minor <> old.subtotal_minor
     or new.shipping_minor <> old.shipping_minor
     or new.total_minor <> old.total_minor
     or new.currency <> old.currency
     or new.idempotency_key <> old.idempotency_key
     or new.payment_provider <> old.payment_provider
     or new.created_at <> old.created_at then
    perform private.raise_api('conflict', 'Order amounts, currency and keys cannot change after checkout.');
  end if;
  -- buyer_id may only become null (ON DELETE SET NULL on account deletion).
  if new.buyer_id is distinct from old.buyer_id and new.buyer_id is not null then
    perform private.raise_api('conflict', 'An order cannot move to another buyer.');
  end if;
  -- The provider payment reference is written once.
  if old.payment_reference is not null and new.payment_reference is distinct from old.payment_reference then
    perform private.raise_api('conflict', 'The payment reference of an order cannot change.');
  end if;
  if new.status <> old.status then
    if not private.order_transition_allowed(old.status, new.status) then
      perform private.raise_api('conflict',
        pg_catalog.format('Cannot change an order from %s to %s.', old.status, new.status));
    end if;
    if old.status = 'pendingPayment' and new.status = 'paid' then
      new.paid_at := coalesce(new.paid_at, now());
    end if;
  end if;
  return new;
end;
$$;
revoke execute on function private.guard_order_update() from public;

drop trigger if exists orders_guard on public.orders;
create trigger orders_guard
  before update on public.orders
  for each row execute function private.guard_order_update();

drop trigger if exists orders_set_updated_at on public.orders;
create trigger orders_set_updated_at
  before update on public.orders
  for each row execute function private.set_updated_at();

create or replace function private.guard_order_item_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Snapshots are immutable; only the FK SET NULL actions may touch a line.
  if new.id <> old.id or new.order_id <> old.order_id or new.kind <> old.kind or new.title <> old.title
     or new.image_url is distinct from old.image_url or new.unit_price_minor <> old.unit_price_minor
     or new.quantity <> old.quantity or new.created_at <> old.created_at
     or (new.product_id is distinct from old.product_id and new.product_id is not null)
     or (new.seller_id is distinct from old.seller_id and new.seller_id is not null) then
    perform private.raise_api('conflict', 'Order lines are snapshots and cannot change.');
  end if;
  return new;
end;
$$;
revoke execute on function private.guard_order_item_update() from public;

drop trigger if exists order_items_guard on public.order_items;
create trigger order_items_guard
  before update on public.order_items
  for each row execute function private.guard_order_item_update();

drop trigger if exists order_items_set_updated_at on public.order_items;
create trigger order_items_set_updated_at
  before update on public.order_items
  for each row execute function private.set_updated_at();

create or replace function private.guard_fulfillment_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.id <> old.id or new.order_id <> old.order_id or new.subtotal_minor <> old.subtotal_minor
     or new.currency <> old.currency or new.created_at <> old.created_at
     or (new.seller_id is distinct from old.seller_id and new.seller_id is not null) then
    perform private.raise_api('conflict', 'Order slice amounts and ownership cannot change.');
  end if;
  if new.status <> old.status and not private.slice_transition_allowed(old.status, new.status) then
    perform private.raise_api('conflict',
      pg_catalog.format('Cannot change an order from %s to %s.', old.status, new.status));
  end if;
  if new.refund_status <> old.refund_status then
    if not (
      (old.refund_status = 'none' and new.refund_status = 'required'
         and old.status = 'paid' and new.status = 'cancelled')
      or (old.refund_status = 'required' and new.refund_status = 'refunded')
    ) then
      perform private.raise_api('conflict',
        pg_catalog.format('Cannot change a refund from %s to %s.', old.refund_status, new.refund_status));
    end if;
  end if;
  if new.refund_minor <> old.refund_minor and not (old.refund_status = 'none' and new.refund_status = 'required') then
    perform private.raise_api('conflict', 'The refund amount is fixed when the slice is cancelled.');
  end if;
  return new;
end;
$$;
revoke execute on function private.guard_fulfillment_update() from public;

drop trigger if exists order_fulfillments_guard on public.order_fulfillments;
create trigger order_fulfillments_guard
  before update on public.order_fulfillments
  for each row execute function private.guard_fulfillment_update();

drop trigger if exists order_fulfillments_set_updated_at on public.order_fulfillments;
create trigger order_fulfillments_set_updated_at
  before update on public.order_fulfillments
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- Read helpers
-- ---------------------------------------------------------------------------------------------

-- Order.refundPendingMinor: cancelled paid slices whose refund is not settled yet.
-- PostgREST computed field (select=*,refund_pending_minor). Runs as the caller (RLS applies).
create or replace function public.refund_pending_minor(p_order public.orders)
returns bigint
language sql
stable
set search_path = ''
as $$
  select coalesce(pg_catalog.sum(f.refund_minor), 0)::bigint
  from public.order_fulfillments f
  where f.order_id = p_order.id and f.refund_status = 'required'
$$;
revoke execute on function public.refund_pending_minor(public.orders) from public, anon, authenticated;
grant execute on function public.refund_pending_minor(public.orders) to authenticated, service_role;

-- API.md OrderItem JSON (nil fields omitted).
create or replace function private.order_item_json(p_item public.order_items)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
    'productId', p_item.product_id, 'title', p_item.title, 'imageURL', p_item.image_url,
    'unitPriceMinor', p_item.unit_price_minor, 'quantity', p_item.quantity, 'sellerId', p_item.seller_id))
$$;
revoke execute on function private.order_item_json(public.order_items) from public;

-- API.md Order JSON, built with the definer's rights (callers check ownership first).
create or replace function private.order_json(p_order_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
    'id', o.id,
    'items', coalesce((
      select pg_catalog.jsonb_agg(private.order_item_json(i) order by i.created_at, i.title, i.id)
      from public.order_items i where i.order_id = o.id), '[]'::jsonb),
    'subtotalMinor', o.subtotal_minor,
    'shippingMinor', o.shipping_minor,
    'totalMinor', o.total_minor,
    'currency', o.currency,
    'status', o.status,
    'shippingAddress', o.shipping_address,
    'refundPendingMinor', (
      select coalesce(pg_catalog.sum(f.refund_minor), 0)::bigint
      from public.order_fulfillments f where f.order_id = o.id and f.refund_status = 'required'),
    'createdAt', private.iso(o.created_at),
    'updatedAt', private.iso(o.updated_at)
  ))
  from public.orders o
  where o.id = p_order_id
$$;
revoke execute on function private.order_json(uuid) from public;

-- API.md SellerOrder JSON for one slice: this seller's lines only, buyer summary omitted once the
-- buyer deleted their account (`buyer.avatarPath` is the storage path in bucket avatars).
create or replace function private.seller_order_json(p_slice_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
    'id', f.id,
    'orderId', f.order_id,
    'buyer', (
      select pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
        'id', pr.id, 'displayName', pr.display_name, 'avatarPath', pr.avatar_path, 'level', pr.level))
      from public.profiles pr where pr.id = o.buyer_id),
    'items', coalesce((
      select pg_catalog.jsonb_agg(private.order_item_json(i) order by i.created_at, i.title, i.id)
      from public.order_items i
      where i.order_id = f.order_id and i.seller_id is not distinct from f.seller_id), '[]'::jsonb),
    'subtotalMinor', f.subtotal_minor,
    'currency', f.currency,
    'status', f.status,
    'refundStatus', f.refund_status,
    'shippingAddress', o.shipping_address,
    'trackingNumber', f.tracking_number,
    'createdAt', private.iso(f.created_at),
    'updatedAt', private.iso(f.updated_at)
  ))
  from public.order_fulfillments f
  join public.orders o on o.id = f.order_id
  where f.id = p_slice_id
$$;
revoke execute on function private.seller_order_json(uuid) from public;

-- ---------------------------------------------------------------------------------------------
-- Grants and RLS: read-only for clients.
--   orders:             the buyer (GET /me/orders, /me/orders/:id); admins
--   order_items:        the buyer of the order, or the seller of that line; admins
--   order_fulfillments: the seller of the slice, or the buyer of the order; admins
-- Sellers read their incoming orders (with the shipping address) through public.seller_orders().
-- ---------------------------------------------------------------------------------------------
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_fulfillments enable row level security;

revoke all on public.orders, public.order_items, public.order_fulfillments from anon, authenticated;
grant all on public.orders, public.order_items, public.order_fulfillments to service_role;
grant select on public.orders, public.order_items, public.order_fulfillments to authenticated;

drop policy if exists orders_select_buyer on public.orders;
create policy orders_select_buyer on public.orders
  for select to authenticated
  using (buyer_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists order_items_select_party on public.order_items;
create policy order_items_select_party on public.order_items
  for select to authenticated
  using (
    order_id in (select o.id from public.orders o where o.buyer_id = (select auth.uid()))
    or seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    or (select private.is_admin())
  );

drop policy if exists order_fulfillments_select_party on public.order_fulfillments;
create policy order_fulfillments_select_party on public.order_fulfillments
  for select to authenticated
  using (
    seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    or order_id in (select o.id from public.orders o where o.buyer_id = (select auth.uid()))
    or (select private.is_admin())
  );

commit;
