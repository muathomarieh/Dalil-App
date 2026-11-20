-- Dalil Store: checkout (POST /me/orders, server CheckoutService.placeOrder), one transaction:
--   1. replay: an order with the same (buyer, idempotency key) is returned as-is
--   2. lock the buyer's profile (FOR SHARE here; FOR UPDATE since 20261120003000, which also blocks
--      concurrent cart inserts) and cart rows, re-check the key, lock the products FOR UPDATE in id order
--   3. validate: active, not digital, stock, single currency, address when anything is physical
--   4. snapshot prices, decrement stock (`update ... where stock >= qty`), insert order + items +
--      one fulfillment per seller, clear the cart
-- Concurrent buyers of the last unit serialize on the product row lock; the loser sees the new
-- stock and gets 422. A concurrent duplicate key hits the unique constraint and replays.
--
-- The provider payment is created afterwards by the `checkout` Edge Function (no network I/O
-- while rows are locked). If that fails the order stays pendingPayment and retrying with the same
-- key creates it. Calling public.checkout() directly is safe: it is exactly that state.

begin;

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
    -- Serialises with account deletion (deleting the profile row locks it). Replaced by FOR UPDATE
    -- in 20261120003000: FOR SHARE does not stop a concurrent cart insert.
    perform 1 from public.profiles pr where pr.id = p_buyer_id for share;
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

-- What the checkout Edge Function needs: the API Order plus the stored payment fields.
create or replace function private.checkout_result(p_order_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
    'order', private.order_json(o.id),
    'paymentProvider', o.payment_provider,
    'paymentReference', o.payment_reference
  ))
  from public.orders o where o.id = p_order_id
$$;
revoke execute on function private.checkout_result(uuid) from public;

-- POST /me/orders. Returns { order: Order, paymentProvider, paymentReference? }.
create or replace function public.checkout(p_idempotency_key text, p_shipping_address jsonb default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := (select auth.uid());
  v_order_id uuid;
begin
  if v_uid is null then
    perform private.raise_api('unauthorized', 'Sign in to check out.');
  end if;
  v_order_id := private.checkout(v_uid, p_idempotency_key, p_shipping_address);
  -- Separate statement: the stable reader must see the rows checkout just wrote.
  return private.checkout_result(v_order_id);
end;
$$;
revoke execute on function public.checkout(text, jsonb) from public, anon, authenticated;
grant execute on function public.checkout(text, jsonb) to authenticated;

-- GET /me/orders/:id as the API Order JSON (404 unless the caller is the buyer). Lists can use
-- plain selects: orders?select=*,order_items(*),refund_pending_minor&order=created_at.desc,id.desc
create or replace function public.my_order(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    perform private.raise_api('unauthorized', 'Sign in first.');
  end if;
  if not exists (select 1 from public.orders o where o.id = p_order_id and o.buyer_id = v_uid) then
    perform private.raise_api('not_found', 'Order not found.');
  end if;
  return private.order_json(p_order_id);
end;
$$;
revoke execute on function public.my_order(uuid) from public, anon, authenticated;
grant execute on function public.my_order(uuid) to authenticated, service_role;

commit;
