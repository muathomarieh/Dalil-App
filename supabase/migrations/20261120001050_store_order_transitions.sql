-- Dalil Store: order transitions (server OrderStateMachine + OrderTransitions + stock restore).
--
-- Internal building blocks, owner-only (EXECUTE revoked from every API role). They are called by
-- the security definer RPCs in later migrations (checkout, seller, payments, expiry, account
-- deletion), which do the auth checks.
--
-- Lock order is always: order -> fulfillment -> products (by id), the same as checkout, which
-- rules out deadlocks between checkout, payment, seller updates and expiry.
--
--   payment (system):  pendingPayment -> paid (order + every slice)
--                      pendingPayment -> cancelled (failed / expired / buyer deleted; stock restored)
--   seller (own slice): paid -> shipped | delivered | cancelled, shipped -> delivered
--                      cancelling a paid slice restores its stock and records a refund
--                      (refund_status required, refund_minor = slice subtotal + shipping share)
--   orders.status is then re-aggregated from the slices.

begin;

-- Locks and returns an order row; 404 when missing.
create or replace function private.lock_order(p_order_id uuid)
returns public.orders
language plpgsql
set search_path = ''
as $$
declare
  v_order public.orders;
begin
  select * into v_order from public.orders o where o.id = p_order_id for update;
  if not found then
    perform private.raise_api('not_found', 'Order not found.');
  end if;
  return v_order;
end;
$$;

-- Puts reserved quantities back for limited-stock products of an order (optionally one seller's
-- slice). Products are locked in id order first, matching checkout's lock order.
create or replace function private.restore_stock(p_order_id uuid, p_seller_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform 1
  from public.products p
  where p.id in (
      select i.product_id from public.order_items i
      where i.order_id = p_order_id and (p_seller_id is null or i.seller_id = p_seller_id))
    and p.stock is not null
  order by p.id
  for update;

  update public.products p
  set stock = p.stock + s.qty
  from (
    select i.product_id, pg_catalog.sum(i.quantity)::integer as qty
    from public.order_items i
    where i.order_id = p_order_id and i.product_id is not null
      and (p_seller_id is null or i.seller_id = p_seller_id)
    group by i.product_id
  ) s
  where p.id = s.product_id and p.stock is not null;
end;
$$;

-- OrderStateMachine.aggregate: refunded when every slice is cancelled and refunded, cancelled when
-- every slice is cancelled, delivered / shipped when all live slices are, else paid.
create or replace function private.aggregate_order_status(p_order_id uuid, p_current text)
returns text
language plpgsql
stable
set search_path = ''
as $$
declare
  v_total        integer;
  v_live         integer;
  v_live_deliv   integer;
  v_live_shipped integer;
  v_all_refunded boolean;
begin
  if p_current in ('pendingPayment', 'refunded') then
    return p_current;
  end if;
  select pg_catalog.count(*),
         pg_catalog.count(*) filter (where f.status <> 'cancelled'),
         pg_catalog.count(*) filter (where f.status = 'delivered'),
         pg_catalog.count(*) filter (where f.status in ('shipped', 'delivered')),
         coalesce(pg_catalog.bool_and(f.refund_status = 'refunded'), false)
    into v_total, v_live, v_live_deliv, v_live_shipped, v_all_refunded
  from public.order_fulfillments f
  where f.order_id = p_order_id;

  if v_total = 0 then
    return p_current;
  end if;
  if v_live = 0 then
    return case when v_all_refunded then 'refunded' else 'cancelled' end;
  end if;
  if v_live_deliv = v_live then
    return 'delivered';
  end if;
  if v_live_shipped = v_live then
    return 'shipped';
  end if;
  return 'paid';
end;
$$;

-- Recomputes orders.status from the slices of an order the caller has locked.
create or replace function private.reaggregate_order(p_order_id uuid)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_current text;
  v_next    text;
begin
  select o.status into v_current from public.orders o where o.id = p_order_id;
  v_next := private.aggregate_order_status(p_order_id, v_current);
  if v_next <> v_current then
    update public.orders set status = v_next where id = p_order_id;
  end if;
  return v_next;
end;
$$;

-- pendingPayment -> cancelled for an order already locked by the caller; restores all stock.
create or replace function private.cancel_locked_unpaid(p_order_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform private.restore_stock(p_order_id, null);
  update public.order_fulfillments set status = 'cancelled'
  where order_id = p_order_id and status = 'pendingPayment';
  update public.orders set status = 'cancelled' where id = p_order_id;
end;
$$;

-- pendingPayment -> paid. 'markedPaid' | 'alreadyPaid'; 409 for cancelled / refunded orders.
create or replace function private.mark_order_paid(p_order_id uuid)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_order public.orders := private.lock_order(p_order_id);
begin
  case v_order.status
    when 'pendingPayment' then
      update public.order_fulfillments set status = 'paid'
      where order_id = p_order_id and status = 'pendingPayment';
      update public.orders set status = 'paid', paid_at = now() where id = p_order_id;
      return 'markedPaid';
    when 'paid', 'shipped', 'delivered' then
      return 'alreadyPaid';
    else
      perform private.raise_api('conflict',
        pg_catalog.format('This order was %s; it can no longer be paid.', v_order.status));
      return null;
  end case;
end;
$$;

-- pendingPayment -> cancelled after a failed payment; no-op (false) for any other status.
create or replace function private.cancel_unpaid_order(p_order_id uuid)
returns boolean
language plpgsql
set search_path = ''
as $$
declare
  v_order public.orders := private.lock_order(p_order_id);
begin
  if v_order.status <> 'pendingPayment' then
    return false;
  end if;
  perform private.cancel_locked_unpaid(p_order_id);
  return true;
end;
$$;

-- The flat per-seller fee charged at checkout for this slice (only slices with physical goods
-- ship), capped by what the order actually charged for shipping.
create or replace function private.slice_shipping_share(p_slice public.order_fulfillments)
returns bigint
language sql
stable
set search_path = ''
as $$
  select case
    when p_slice.seller_id is not null and exists (
      select 1 from public.order_items i
      where i.order_id = p_slice.order_id and i.seller_id = p_slice.seller_id and i.kind = 'physical')
    then least(
      (select c.shipping_fee_minor from public.store_currencies c
       join public.orders o on o.currency = c.code where o.id = p_slice.order_id),
      (select o.shipping_minor from public.orders o where o.id = p_slice.order_id))
    else 0
  end
$$;

-- Cancels a paid slice whose order and slice rows the caller holds: stock back, refund required.
create or replace function private.cancel_locked_paid_slice(p_slice public.order_fulfillments)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if p_slice.seller_id is null then
    perform private.raise_api('conflict', 'This order slice has no seller any more.');
  end if;
  perform private.restore_stock(p_slice.order_id, p_slice.seller_id);
  update public.order_fulfillments
  set status = 'cancelled',
      refund_status = 'required',
      refund_minor = p_slice.subtotal_minor + private.slice_shipping_share(p_slice)
  where id = p_slice.id;
end;
$$;

-- Locks and returns one seller's slice of an order (the order must already be locked); 404.
create or replace function private.lock_slice(p_order_id uuid, p_seller_id uuid)
returns public.order_fulfillments
language plpgsql
set search_path = ''
as $$
declare
  v_slice public.order_fulfillments;
begin
  select * into v_slice from public.order_fulfillments f
  where f.order_id = p_order_id and f.seller_id = p_seller_id
  for update;
  if not found then
    perform private.raise_api('not_found', 'Order not found.');
  end if;
  return v_slice;
end;
$$;

-- A seller moves their slice (OrderTransitions.updateSlice). Repeating the current status is
-- idempotent and may attach / correct a tracking number. Returns the slice id.
create or replace function private.update_slice(
  p_order_id uuid, p_seller_id uuid, p_target text, p_tracking_number text)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_order    public.orders := private.lock_order(p_order_id);
  v_slice    public.order_fulfillments := private.lock_slice(p_order_id, p_seller_id);
  v_tracking text := nullif(pg_catalog.btrim(coalesce(p_tracking_number, '')), '');
begin
  if pg_catalog.char_length(v_tracking) > 100 then
    perform private.raise_api('validation_failed', 'trackingNumber must be at most 100 characters.');
  end if;

  if v_slice.status = p_target then
    if v_tracking is not null and p_target in ('shipped', 'delivered') then
      update public.order_fulfillments set tracking_number = v_tracking where id = v_slice.id;
    end if;
  else
    if not ((v_slice.status, p_target) in
            (('paid', 'shipped'), ('paid', 'delivered'), ('paid', 'cancelled'), ('shipped', 'delivered'))) then
      perform private.raise_api('conflict',
        pg_catalog.format('Cannot change an order from %s to %s.', v_slice.status, p_target));
    end if;
    if p_target = 'cancelled' then
      perform private.cancel_locked_paid_slice(v_slice);
    else
      update public.order_fulfillments set status = p_target where id = v_slice.id;
    end if;
    if v_tracking is not null then
      update public.order_fulfillments set tracking_number = v_tracking where id = v_slice.id;
    end if;
  end if;

  perform private.reaggregate_order(v_order.id);
  return v_slice.id;
end;
$$;

-- paid -> cancelled for one seller's slice without a seller request (account deletion).
-- Returns the slice id when cancelled, null if the slice was not paid any more.
create or replace function private.cancel_paid_slice(p_order_id uuid, p_seller_id uuid)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_order public.orders := private.lock_order(p_order_id);
  v_slice public.order_fulfillments := private.lock_slice(p_order_id, p_seller_id);
begin
  if v_slice.status <> 'paid' then
    return null;
  end if;
  perform private.cancel_locked_paid_slice(v_slice);
  perform private.reaggregate_order(v_order.id);
  return v_slice.id;
end;
$$;

-- required -> refunded once the provider returned the money. false for any other state.
create or replace function private.mark_slice_refunded(p_slice_id uuid)
returns boolean
language plpgsql
set search_path = ''
as $$
declare
  v_order_id uuid;
begin
  select f.order_id into v_order_id from public.order_fulfillments f where f.id = p_slice_id;
  if not found then
    return false;
  end if;
  perform private.lock_order(v_order_id);
  update public.order_fulfillments set refund_status = 'refunded'
  where id = p_slice_id and refund_status = 'required';
  if not found then
    return false;
  end if;
  perform private.reaggregate_order(v_order_id);
  return true;
end;
$$;

-- The `mock` provider refunds at once and has no external side, so its refunds are settled in
-- the same transaction. Real providers settle later in the settle-refunds Edge Function;
-- `disabled` (or an order paid through another provider) leaves the refund `required`.
create or replace function private.settle_inline_refund(p_slice_id uuid)
returns boolean
language plpgsql
set search_path = ''
as $$
begin
  if private.payment_provider() = 'mock' and exists (
    select 1 from public.order_fulfillments f
    join public.orders o on o.id = f.order_id
    where f.id = p_slice_id and f.refund_status = 'required' and o.payment_provider = 'mock'
  ) then
    return private.mark_slice_refunded(p_slice_id);
  end if;
  return false;
end;
$$;

revoke execute on function private.lock_order(uuid) from public;
revoke execute on function private.restore_stock(uuid, uuid) from public;
revoke execute on function private.aggregate_order_status(uuid, text) from public;
revoke execute on function private.reaggregate_order(uuid) from public;
revoke execute on function private.cancel_locked_unpaid(uuid) from public;
revoke execute on function private.mark_order_paid(uuid) from public;
revoke execute on function private.cancel_unpaid_order(uuid) from public;
revoke execute on function private.slice_shipping_share(public.order_fulfillments) from public;
revoke execute on function private.cancel_locked_paid_slice(public.order_fulfillments) from public;
revoke execute on function private.lock_slice(uuid, uuid) from public;
revoke execute on function private.update_slice(uuid, uuid, text, text) from public;
revoke execute on function private.cancel_paid_slice(uuid, uuid) from public;
revoke execute on function private.mark_slice_refunded(uuid) from public;
revoke execute on function private.settle_inline_refund(uuid) from public;

commit;
