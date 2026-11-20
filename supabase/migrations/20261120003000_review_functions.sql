-- Review fixes: functions and grants (see docs/database/REVIEW.md).
--
--   1. private.checkout locks the buyer's profile FOR UPDATE instead of FOR SHARE. FOR SHARE did not
--      block a cart line inserted concurrently (a second device), and each statement of the
--      function takes a fresh snapshot, so such a line was copied into order_items without stock
--      validation or reservation and the order total disagreed with its lines. Every cart_items
--      insert takes FOR KEY SHARE on the profile (foreign key check), which FOR UPDATE blocks.
--   2. private.store_before_profile_delete also cancels unpaid orders that contain a slice of the
--      deleted seller. Before, such an order stayed payable with a seller-less slice that could be
--      paid but never fulfilled, cancelled or refunded.
--   3. private.order_json reuses public.refund_pending_minor() instead of repeating its query.
--   4. public.delete_my_account() is dropped: since 20261120002010 only service_role could execute
--      it, and it needs auth.uid(), so it was unreachable dead code. Account deletion is the
--      delete-account Edge Function (auth.admin.deleteUser).
--   5. EXECUTE on private.slice_transition_allowed / order_transition_allowed is revoked from
--      authenticated: only the guard triggers call them, and clients cannot write those tables.

begin;

-- 1. ------------------------------------------------------------------------------------------
create or replace function private.checkout(p_buyer_id uuid, p_idempotency_key text, p_shipping_address jsonb)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_key        text := pg_catalog.btrim(coalesce(p_idempotency_key, ''));
  v_provider   text := private.payment_provider();
  v_address    jsonb;
  v_order_id   uuid;
  v_line       record;
  v_lines      integer := 0;
  v_currencies text[];
  v_currency   text;
  v_subtotal   numeric := 0;
  v_physical   integer;
  v_shipping   bigint;
begin
  if v_provider = 'disabled' then
    perform private.raise_api('unavailable', 'Checkout is not available yet. You can keep items in your bag.');
  end if;
  if v_key = '' or pg_catalog.char_length(v_key) > 100 then
    perform private.raise_api('validation_failed', 'idempotencyKey must be 1 to 100 characters.');
  end if;
  v_address := private.normalize_address(p_shipping_address);

  select o.id into v_order_id from public.orders o where o.buyer_id = p_buyer_id and o.idempotency_key = v_key;
  if found then
    return v_order_id;
  end if;

  begin
    -- FOR UPDATE (was FOR SHARE): the foreign-key check of every new cart_items row takes FOR KEY
    -- SHARE on this profile row, so a cart line added concurrently (second device) now waits for
    -- this checkout instead of slipping into order_items unvalidated and without reserved stock.
    -- Also serialises with account deletion (deleting the profile row locks it).
    perform 1 from public.profiles pr where pr.id = p_buyer_id for update;
    if not found then
      perform private.raise_api('unauthorized', 'Sign in to check out.');
    end if;
    perform 1 from public.cart_items c where c.user_id = p_buyer_id order by c.product_id for update;

    -- A concurrent request with the same key may have committed while we waited for the cart lock.
    select o.id into v_order_id from public.orders o where o.buyer_id = p_buyer_id and o.idempotency_key = v_key;
    if found then
      return v_order_id;
    end if;

    -- Lock and validate every product of the cart, in id order.
    for v_line in
      select p.id, p.kind, p.title, p.is_active, p.stock, p.seller_id, p.currency, p.price_minor, c.quantity
      from public.cart_items c
      join public.products p on p.id = c.product_id
      where c.user_id = p_buyer_id
      order by p.id
      for update of p
    loop
      v_lines := v_lines + 1;
      if not v_line.is_active then
        perform private.raise_api('validation_failed', pg_catalog.format('''%s'' is no longer available.', v_line.title));
      end if;
      if v_line.kind = 'digital' or v_line.seller_id is null then
        perform private.raise_api('validation_failed',
          pg_catalog.format('''%s'' can only be bought in the app (In-App Purchase).', v_line.title));
      end if;
      if v_line.stock is not null and v_line.quantity > v_line.stock then
        perform private.raise_api('validation_failed', case when v_line.stock = 0
          then pg_catalog.format('''%s'' is sold out.', v_line.title)
          else pg_catalog.format('Only %s of ''%s'' left.', v_line.stock, v_line.title) end);
      end if;
      v_subtotal := v_subtotal + v_line.price_minor::numeric * v_line.quantity;
    end loop;

    if v_lines = 0 then
      perform private.raise_api('validation_failed', 'Your cart is empty.');
    end if;
    if v_subtotal > 9000000000000000000 then
      perform private.raise_api('validation_failed', 'Order total is too large.');
    end if;

    select pg_catalog.array_agg(distinct p.currency order by p.currency),
           pg_catalog.count(distinct p.seller_id) filter (where p.kind = 'physical')
      into v_currencies, v_physical
    from public.cart_items c join public.products p on p.id = c.product_id
    where c.user_id = p_buyer_id;

    if pg_catalog.cardinality(v_currencies) <> 1 then
      perform private.raise_api('validation_failed', pg_catalog.format(
        'All items in one order must use the same currency (found %s).', pg_catalog.array_to_string(v_currencies, ', ')));
    end if;
    v_currency := v_currencies[1];
    if v_physical > 0 and v_address is null then
      perform private.raise_api('validation_failed', 'shippingAddress is required for physical items.');
    end if;
    select c.shipping_fee_minor * v_physical into v_shipping from public.store_currencies c where c.code = v_currency;

    -- Reserve stock. Validated above under the row lock; the guarded update is the safety net.
    for v_line in
      select c.product_id, c.quantity
      from public.cart_items c join public.products p on p.id = c.product_id
      where c.user_id = p_buyer_id and p.stock is not null
      order by c.product_id
    loop
      update public.products set stock = stock - v_line.quantity
      where id = v_line.product_id and stock >= v_line.quantity;
      if not found then
        perform private.raise_api('validation_failed', 'An item in your cart just sold out.');
      end if;
    end loop;

    insert into public.orders (buyer_id, status, subtotal_minor, shipping_minor, total_minor, currency,
                               shipping_address, idempotency_key, payment_provider)
    values (p_buyer_id, 'pendingPayment', v_subtotal::bigint, v_shipping, v_subtotal::bigint + v_shipping,
            v_currency, v_address, v_key, v_provider)
    returning id into v_order_id;

    insert into public.order_items (order_id, product_id, seller_id, kind, title, image_url, unit_price_minor, quantity)
    select v_order_id, p.id, p.seller_id, p.kind, p.title, p.image_urls[1], p.price_minor, c.quantity
    from public.cart_items c join public.products p on p.id = c.product_id
    where c.user_id = p_buyer_id
    order by c.created_at, p.id;

    insert into public.order_fulfillments (order_id, seller_id, status, subtotal_minor, currency)
    select v_order_id, p.seller_id, 'pendingPayment', pg_catalog.sum(p.price_minor * c.quantity)::bigint, v_currency
    from public.cart_items c join public.products p on p.id = c.product_id
    where c.user_id = p_buyer_id
    group by p.seller_id
    order by p.seller_id;

    delete from public.cart_items where user_id = p_buyer_id;
    return v_order_id;
  exception when unique_violation then
    -- Same key committed concurrently: replay it.
    select o.id into v_order_id from public.orders o where o.buyer_id = p_buyer_id and o.idempotency_key = v_key;
    if found then
      return v_order_id;
    end if;
    raise;
  end;
end;
$$;
revoke execute on function private.checkout(uuid, text, jsonb) from public;

-- 2. ------------------------------------------------------------------------------------------
create or replace function private.store_before_profile_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order_id  uuid;
  v_seller_id uuid;
  v_slice_id  uuid;
begin
  -- As a buyer: their own unpaid orders.
  for v_order_id in
    select o.id from public.orders o
    where o.buyer_id = old.id and o.status = 'pendingPayment'
    order by o.id
  loop
    perform private.cancel_unpaid_order(v_order_id);
  end loop;

  select sp.id into v_seller_id from public.seller_profiles sp where sp.user_id = old.id;
  if v_seller_id is not null then
    -- As a seller: other buyers' unpaid orders with a slice of this seller are cancelled whole
    -- (stock restored); the buyer can check out the remaining items again.
    for v_order_id in
      select f.order_id from public.order_fulfillments f
      where f.seller_id = v_seller_id and f.status = 'pendingPayment'
      order by f.order_id
    loop
      perform private.cancel_unpaid_order(v_order_id);
    end loop;

    -- Paid slices: cancelled with a required refund.
    for v_order_id in
      select f.order_id from public.order_fulfillments f
      where f.seller_id = v_seller_id and f.status = 'paid'
      order by f.order_id
    loop
      v_slice_id := private.cancel_paid_slice(v_order_id, v_seller_id);
      if v_slice_id is not null then
        perform private.settle_inline_refund(v_slice_id);
      end if;
    end loop;
  end if;

  update public.orders
  set shipping_address = pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
        'fullName', '', 'phone', '', 'line1', '',
        'city', shipping_address -> 'city', 'country', shipping_address -> 'country'))
  where buyer_id = old.id and shipping_address is not null;

  return old;
end;
$$;
revoke execute on function private.store_before_profile_delete() from public;

-- 3. ------------------------------------------------------------------------------------------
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
    'refundPendingMinor', public.refund_pending_minor(o),
    'createdAt', private.iso(o.created_at),
    'updatedAt', private.iso(o.updated_at)
  ))
  from public.orders o
  where o.id = p_order_id
$$;
revoke execute on function private.order_json(uuid) from public;

-- 4. ------------------------------------------------------------------------------------------
drop function if exists public.delete_my_account();

-- 5. ------------------------------------------------------------------------------------------
revoke execute on function private.slice_transition_allowed(text, text) from authenticated;
revoke execute on function private.order_transition_allowed(text, text) from authenticated;

commit;
