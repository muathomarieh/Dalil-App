-- Dalil Store: RLS and behaviour tests. Plain SQL assertions (DO blocks raise on failure) inside
-- one transaction that is rolled back, so the database is left untouched.
--
-- Run after the shim, all migrations and the seeds:
--   psql -v ON_ERROR_STOP=1 -d dalil_store_check -f supabase/tests/store_rls_test.sql
-- Users are impersonated with request.jwt.claims + `set local role authenticated`.

begin;

-- ---------------------------------------------------------------------------------------------
-- Helpers (session-temporary)
-- ---------------------------------------------------------------------------------------------
create function pg_temp.login(p_uid uuid) returns void
language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', p_uid, 'role', 'authenticated')::text, true);
$$;

-- Runs p_sql and asserts it fails with SQLSTATE p_state.
create function pg_temp.expect_error(p_label text, p_sql text, p_state text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlstate <> p_state then
      raise exception 'FAIL %: expected SQLSTATE %, got % (%)', p_label, p_state, sqlstate, sqlerrm;
    end if;
    raise notice 'ok   %', p_label;
    return;
  end;
  raise exception 'FAIL %: expected SQLSTATE %, statement succeeded', p_label, p_state;
end;
$$;

-- Runs p_sql and asserts how many rows it affected.
create function pg_temp.expect_rows(p_label text, p_sql text, p_rows integer) returns void
language plpgsql as $$
declare
  v_rows integer;
begin
  execute p_sql;
  get diagnostics v_rows = row_count;
  if v_rows <> p_rows then
    raise exception 'FAIL %: expected % rows, got %', p_label, p_rows, v_rows;
  end if;
  raise notice 'ok   %', p_label;
end;
$$;

create function pg_temp.check(p_label text, p_ok boolean) returns void
language plpgsql as $$
begin
  if p_ok is not true then
    raise exception 'FAIL %', p_label;
  end if;
  raise notice 'ok   %', p_label;
end;
$$;

grant execute on all functions in schema pg_temp to anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Fixtures (as the migration owner)
--   buyer A c..a1, buyer B c..a2 (travelers); seller S c..b1, seller T c..b2 (business)
--   P1 physical of S, stock 2, 10.000 JOD · P2 experience of S, 5.000 JOD · P3 physical of T,
--   stock 5, 3.000 JOD · D1 = seeded digital com.dalil.ar.petra.premium
-- ---------------------------------------------------------------------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
  ('c0000000-0000-4000-8000-0000000000a1', 'a@test.dalil', '{"displayName":"Buyer A","userType":"Traveler"}'),
  ('c0000000-0000-4000-8000-0000000000a2', 'b@test.dalil', '{"displayName":"Buyer B","userType":"Traveler"}'),
  ('c0000000-0000-4000-8000-0000000000b1', 's@test.dalil', '{"displayName":"Seller S","userType":"Business"}'),
  ('c0000000-0000-4000-8000-0000000000b2', 't@test.dalil', '{"displayName":"Seller T","userType":"Business"}');

insert into public.seller_profiles (id, user_id, store_name, city) values
  ('d0000000-0000-4000-8000-0000000000b1', 'c0000000-0000-4000-8000-0000000000b1', 'Shop S', 'Amman'),
  ('d0000000-0000-4000-8000-0000000000b2', 'c0000000-0000-4000-8000-0000000000b2', 'Shop T', 'Aqaba');

insert into public.products (id, kind, category, seller_id, title, price_minor, currency, stock, image_urls) values
  ('e0000000-0000-4000-8000-000000000001', 'physical', 'crafts', 'd0000000-0000-4000-8000-0000000000b1', 'P1', 10000, 'JOD', 2, '{p1}'),
  ('e0000000-0000-4000-8000-000000000002', 'experience', 'tours', 'd0000000-0000-4000-8000-0000000000b1', 'P2', 5000, 'JOD', null, '{}'),
  ('e0000000-0000-4000-8000-000000000003', 'physical', 'souvenirs', 'd0000000-0000-4000-8000-0000000000b2', 'P3', 3000, 'JOD', 5, '{}');

update private.store_settings set payment_provider = 'mock' where id;

-- ---------------------------------------------------------------------------------------------
-- 1. Catalog constraints (any writer)
-- ---------------------------------------------------------------------------------------------
select pg_temp.expect_error('digital item with a seller is rejected',
  $$insert into public.products (kind, category, seller_id, title, price_minor, currency, app_store_product_id)
    values ('digital', 'guides', 'd0000000-0000-4000-8000-0000000000b1', 'x', 100, 'JOD', 'x.y')$$, 'PT422');
select pg_temp.expect_error('physical item without a seller is rejected (CHECK)',
  $$insert into public.products (kind, category, title, price_minor, currency)
    values ('physical', 'crafts', 'x', 100, 'JOD')$$, '23514');
select pg_temp.expect_error('digital item without an App Store id is rejected (CHECK)',
  $$insert into public.products (kind, category, title, price_minor, currency)
    values ('digital', 'guides', 'x', 100, 'JOD')$$, '23514');
select pg_temp.expect_error('stock on an experience is rejected',
  $$update public.products set stock = 3 where id = 'e0000000-0000-4000-8000-000000000002'$$, 'PT422');
select pg_temp.check('the seeded App Store catalog has exactly the 6 canonical products',
  (select array_agg(app_store_product_id order by app_store_product_id) from public.products where kind = 'digital')
  = array['com.dalil.ar.jerash.premium', 'com.dalil.ar.petra.premium', 'com.dalil.cosmetic.frame.golden',
          'com.dalil.guide.amman.food', 'com.dalil.guide.wadirum.nightsky', 'com.dalil.pro.monthly']);
select pg_temp.check('the seed links the Petra AR tour (migration reference row) to the seeded place',
  (select pr.place_id = pl.id from public.products pr, public.places pl
   where pr.app_store_product_id = 'com.dalil.ar.petra.premium' and pl.slug = 'petra'));

-- ---------------------------------------------------------------------------------------------
-- 2. anon
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select pg_temp.check('anon can browse products', (select count(*) from public.products) >= 3);
select pg_temp.check('anon can read store_config', (public.store_config() ->> 'checkoutEnabled')::boolean);
select pg_temp.expect_error('anon cannot read carts', $$select * from public.cart_items$$, '42501');
select pg_temp.expect_error('anon cannot read orders', $$select * from public.orders$$, '42501');
select pg_temp.expect_error('anon cannot check out', $$select public.checkout('k', null)$$, '42501');
reset role;

-- ---------------------------------------------------------------------------------------------
-- 3. Cart: own rows only, digital rejected
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-0000000000a1');
set local role authenticated;
select pg_temp.expect_rows('A adds P1 x1 to the cart',
  $$insert into public.cart_items (product_id, quantity) values ('e0000000-0000-4000-8000-000000000001', 1)
    on conflict (user_id, product_id) do update set product_id = excluded.product_id, quantity = excluded.quantity$$, 1);
select pg_temp.expect_rows('A upserts P1 to x2',
  $$insert into public.cart_items (product_id, quantity) values ('e0000000-0000-4000-8000-000000000001', 2)
    on conflict (user_id, product_id) do update set product_id = excluded.product_id, quantity = excluded.quantity$$, 1);
select pg_temp.expect_error('A cannot put a digital item in the cart',
  $$insert into public.cart_items (product_id, quantity) values ('3eb95b0b-dedb-444b-847a-3325900134d0', 1)$$, 'PT422');
select pg_temp.expect_error('A cannot exceed stock',
  $$update public.cart_items set quantity = 3 where product_id = 'e0000000-0000-4000-8000-000000000001'$$, 'PT422');
select pg_temp.expect_error('A cannot write a cart row for B',
  $$insert into public.cart_items (user_id, product_id, quantity)
    values ('c0000000-0000-4000-8000-0000000000a2', 'e0000000-0000-4000-8000-000000000003', 1)$$, '42501');
select pg_temp.expect_rows('A cannot change any price (RLS: 0 rows)', $$update public.products set price_minor = 1$$, 0);
select pg_temp.expect_rows('A cannot change stock directly (RLS: 0 rows)', $$update public.products set stock = 99$$, 0);
select pg_temp.expect_rows('A cannot touch another seller''s listing (RLS: 0 rows)',
  $$update public.products set title = 'hacked' where id = 'e0000000-0000-4000-8000-000000000001'$$, 0);
select pg_temp.expect_error('A (traveler) cannot create a seller profile',
  $$insert into public.seller_profiles (store_name, city) values ('Mine', 'Amman')$$, '42501');
reset role;

select pg_temp.login('c0000000-0000-4000-8000-0000000000a2');
set local role authenticated;
select pg_temp.check('B cannot see A''s cart', (select count(*) from public.cart_items) = 0);
select pg_temp.expect_rows('B cannot delete A''s cart rows', $$delete from public.cart_items$$, 0);
select pg_temp.expect_rows('B adds P1 x1 (stock is still 2)',
  $$insert into public.cart_items (product_id, quantity) values ('e0000000-0000-4000-8000-000000000001', 1)$$, 1);
reset role;

-- ---------------------------------------------------------------------------------------------
-- 4. Sellers: own listings only, physical / experience only
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-0000000000b1');
set local role authenticated;
select pg_temp.expect_rows('S creates a listing',
  $$insert into public.products (seller_id, kind, category, title, price_minor, currency, stock)
    values ('d0000000-0000-4000-8000-0000000000b1', 'physical', 'food', ' Za''atar ', 1500, 'jod', 10)$$, 1);
select pg_temp.check('listing text and currency are normalised',
  exists (select 1 from public.products where title = 'Za''atar' and currency = 'JOD'));
select pg_temp.expect_error('S cannot list a digital item',
  $$insert into public.products (seller_id, kind, category, title, price_minor, currency)
    values ('d0000000-0000-4000-8000-0000000000b1', 'digital', 'cosmetics', 'Frame', 100, 'JOD')$$, 'PT422');
select pg_temp.expect_error('S cannot use a Dalil-only category',
  $$insert into public.products (seller_id, kind, category, title, price_minor, currency)
    values ('d0000000-0000-4000-8000-0000000000b1', 'experience', 'guides', 'Guide', 100, 'JOD')$$, 'PT422');
select pg_temp.expect_error('S cannot list under T''s storefront',
  $$insert into public.products (seller_id, kind, category, title, price_minor, currency)
    values ('d0000000-0000-4000-8000-0000000000b2', 'physical', 'food', 'x', 100, 'JOD')$$, '42501');
select pg_temp.expect_rows('S cannot edit T''s listing (0 rows)',
  $$update public.products set price_minor = 1 where id = 'e0000000-0000-4000-8000-000000000003'$$, 0);
select pg_temp.expect_error('S cannot edit rating (not granted)',
  $$update public.products set rating = 5 where id = 'e0000000-0000-4000-8000-000000000002'$$, '42501');
select pg_temp.expect_error('S cannot verify itself',
  $$update public.seller_profiles set is_verified = true$$, '42501');
select pg_temp.expect_rows('S soft-deletes its own listing (DELETE = is_active false)',
  $$update public.products set is_active = false where title = 'Za''atar'$$, 1);
select pg_temp.expect_error('S cannot hard-delete listings', $$delete from public.products where title = 'Za''atar'$$, '42501');
reset role;

-- ---------------------------------------------------------------------------------------------
-- 5. Checkout: atomic stock decrement, idempotency, insufficient stock
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-0000000000a1');
set local role authenticated;
select pg_temp.expect_error('checkout needs an address for physical goods',
  $$select public.checkout('key-a1', null)$$, 'PT422');
select pg_temp.expect_error('checkout rejects an invalid country',
  $$select public.checkout('key-a1', '{"fullName":"A","phone":"1","line1":"x","city":"Amman","country":"Jordan"}')$$, 'PT422');
do $$
declare
  v_first  jsonb;
  v_replay jsonb;
begin
  v_first := public.checkout('key-a1', '{"fullName":" A ","phone":"07","line1":"Street 1","city":"Amman","country":"jo"}');
  v_replay := public.checkout('key-a1', null);
  perform pg_temp.check('checkout returns a pendingPayment order',
    v_first #>> '{order,status}' = 'pendingPayment' and v_first ->> 'paymentProvider' = 'mock');
  perform pg_temp.check('totals: 2 x 10.000 + 2.500 shipping',
    (v_first #>> '{order,subtotalMinor}')::bigint = 20000 and (v_first #>> '{order,shippingMinor}')::bigint = 2500
    and (v_first #>> '{order,totalMinor}')::bigint = 22500 and (v_first #>> '{order,refundPendingMinor}')::bigint = 0);
  perform pg_temp.check('address normalised', v_first #>> '{order,shippingAddress,country}' = 'JO'
    and v_first #>> '{order,shippingAddress,fullName}' = 'A' and not (v_first #> '{order,shippingAddress}' ? 'line2'));
  perform pg_temp.check('same idempotency key replays the same order', v_first #>> '{order,id}' = v_replay #>> '{order,id}');
  perform pg_temp.check('stock decremented to 0', (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000001') = 0);
  perform pg_temp.check('cart cleared', (select count(*) from public.cart_items) = 0);
  perform pg_temp.check('price / title snapshot on the line',
    exists (select 1 from public.order_items where unit_price_minor = 10000 and title = 'P1' and quantity = 2 and image_url = 'p1'));
  perform pg_temp.check('A sees its order', (select count(*) from public.orders) = 1);
  perform pg_temp.check('one slice per seller', (select count(*) from public.order_fulfillments) = 1);
  perform pg_temp.check('my_order returns the buyer''s order', public.my_order((v_first #>> '{order,id}')::uuid) = v_first -> 'order');
  perform set_config('test.a_order', v_first #>> '{order,id}', true);
end
$$;
select pg_temp.expect_error('A cannot change an order status directly', $$update public.orders set status = 'paid'$$, '42501');
select pg_temp.expect_error('A cannot insert an order', $$insert into public.orders (subtotal_minor, shipping_minor, total_minor, currency, idempotency_key, payment_provider) values (1, 0, 1, 'JOD', 'x', 'mock')$$, '42501');
select pg_temp.expect_error('A cannot mark an order paid (service role only)',
  $$select public.store_mark_order_paid((select id from public.orders limit 1))$$, '42501');
select pg_temp.expect_error('checkout with an empty cart', $$select public.checkout('key-a2', null)$$, 'PT422');
reset role;

select pg_temp.login('c0000000-0000-4000-8000-0000000000a2');
set local role authenticated;
select pg_temp.check('B cannot read A''s order, lines or slices',
  (select count(*) from public.orders) = 0 and (select count(*) from public.order_items) = 0
  and (select count(*) from public.order_fulfillments) = 0);
select pg_temp.expect_error('B gets 404 for A''s order via my_order',
  $$select public.my_order(current_setting('test.a_order')::uuid)$$, 'PT404');
select pg_temp.expect_error('B''s checkout fails: P1 sold out meanwhile',
  $$select public.checkout('key-b1', '{"fullName":"B","phone":"1","line1":"x","city":"Irbid","country":"JO"}')$$, 'PT422');
select pg_temp.check('failed checkout changed nothing',
  (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000001') = 0
  and (select count(*) from public.cart_items) = 1);
select pg_temp.expect_rows('B empties the cart', $$delete from public.cart_items$$, 1);
reset role;

-- The guarded decrement itself: no row is updated when stock < qty.
select pg_temp.expect_rows('update ... where stock >= qty never overdraws',
  $$update public.products set stock = stock - 1 where id = 'e0000000-0000-4000-8000-000000000001' and stock >= 1$$, 0);

update private.store_settings set payment_provider = 'disabled' where id;
select pg_temp.login('c0000000-0000-4000-8000-0000000000a2');
set local role authenticated;
select pg_temp.expect_error('checkout answers 503 while the provider is disabled', $$select public.checkout('k', null)$$, 'PT503');
reset role;
update private.store_settings set payment_provider = 'mock' where id;

-- ---------------------------------------------------------------------------------------------
-- 6. Order state machine
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-0000000000b1');
set local role authenticated;
select pg_temp.expect_error('seller cannot touch an unpaid slice',
  $$select public.seller_update_order((select order_id from public.order_fulfillments limit 1), 'shipped')$$, 'PT409');
select pg_temp.check('seller sees its slice with the shipping address',
  (public.seller_orders() #>> '{items,0,shippingAddress,city}') = 'Amman');
reset role;

select pg_temp.login('c0000000-0000-4000-8000-0000000000b2');
set local role authenticated;
select pg_temp.expect_error('another seller gets 404 for an order without its slice',
  $$select public.seller_update_order((select id from public.orders where idempotency_key = 'key-a1'), 'shipped')$$, 'PT404');
reset role;

select pg_temp.login('c0000000-0000-4000-8000-0000000000a1');
set local role authenticated;
select pg_temp.expect_error('a traveler cannot use the seller RPCs', $$select public.seller_stats()$$, 'PT403');
reset role;

-- Payment (service role path), then seller transitions.
select pg_temp.check('mark paid', public.store_mark_order_paid((select id from public.orders where idempotency_key = 'key-a1')) = 'markedPaid');
select pg_temp.check('mark paid again is idempotent', public.store_mark_order_paid((select id from public.orders where idempotency_key = 'key-a1')) = 'alreadyPaid');

select pg_temp.login('c0000000-0000-4000-8000-0000000000b1');
set local role authenticated;
do $$
declare
  v_order uuid := (select order_id from public.order_fulfillments limit 1);
  v_res   jsonb;
begin
  v_res := public.seller_update_order(v_order, 'shipped', ' TRK-1 ');
  perform pg_temp.check('paid -> shipped with tracking', v_res ->> 'status' = 'shipped' and v_res ->> 'trackingNumber' = 'TRK-1');
  perform pg_temp.check('sellers cannot read the buyer''s order row', not exists (select 1 from public.orders o where o.id = v_order));
  v_res := public.seller_update_order(v_order, 'shipped', 'TRK-2');
  perform pg_temp.check('repeating the status is idempotent and updates tracking', v_res ->> 'trackingNumber' = 'TRK-2');
end
$$;
select pg_temp.expect_error('shipped -> cancelled is illegal',
  $$select public.seller_update_order((select order_id from public.order_fulfillments limit 1), 'cancelled')$$, 'PT409');
select pg_temp.expect_error('status outside shipped|delivered|cancelled is 422',
  $$select public.seller_update_order((select order_id from public.order_fulfillments limit 1), 'paid')$$, 'PT422');
select pg_temp.check('shipped -> delivered',
  public.seller_update_order((select order_id from public.order_fulfillments limit 1), 'delivered') ->> 'status' = 'delivered');
select pg_temp.check('seller stats', (public.seller_stats() ->> 'revenueThisMonthMinor')::bigint = 20000);
reset role;

select pg_temp.check('buyer order aggregate is delivered',
  (select status from public.orders where idempotency_key = 'key-a1') = 'delivered');
select pg_temp.expect_error('even the service role cannot move delivered -> pendingPayment (guard trigger)',
  $$update public.orders set status = 'pendingPayment' where idempotency_key = 'key-a1'$$, 'PT409');
select pg_temp.expect_error('money columns are immutable',
  $$update public.orders set total_minor = 1, subtotal_minor = 1, shipping_minor = 0 where idempotency_key = 'key-a1'$$, 'PT409');
select pg_temp.expect_error('order lines are immutable',
  $$update public.order_items set unit_price_minor = 1$$, 'PT409');

-- Cancel a paid slice: stock restored, refund required -> settled inline by the mock provider.
update public.products set stock = 5 where id = 'e0000000-0000-4000-8000-000000000001';
select pg_temp.login('c0000000-0000-4000-8000-0000000000a1');
set local role authenticated;
insert into public.cart_items (product_id, quantity) values
  ('e0000000-0000-4000-8000-000000000001', 1), ('e0000000-0000-4000-8000-000000000002', 2),
  ('e0000000-0000-4000-8000-000000000003', 1);
select pg_temp.check('two-seller checkout: shipping for 2 physical sellers',
  (public.checkout('key-a3', '{"fullName":"A","phone":"1","line1":"x","city":"Amman","country":"JO"}')
    #>> '{order,shippingMinor}')::bigint = 5000);
reset role;
select public.store_mark_order_paid((select id from public.orders where idempotency_key = 'key-a3'));
select pg_temp.login('c0000000-0000-4000-8000-0000000000b1');
set local role authenticated;
do $$
declare
  -- Sellers cannot read orders; they address the order by the orderId of their paid slice.
  v_res jsonb := public.seller_update_order((select order_id from public.order_fulfillments where status = 'paid' limit 1), 'cancelled');
begin
  perform pg_temp.check('seller cancels its paid slice; mock refund settled at once', v_res ->> 'refundStatus' = 'refunded');
  perform pg_temp.check('seller sees only its own lines', jsonb_array_length(v_res -> 'items') = 2);
end
$$;
reset role;
select pg_temp.check('stock restored for the cancelled slice only',
  (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000001') = 5
  and (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000003') = 4);
select pg_temp.check('refund = slice subtotal + shipping share (20.000 + 2.500)',
  (select refund_minor from public.order_fulfillments where seller_id = 'd0000000-0000-4000-8000-0000000000b1'
     and order_id = (select id from public.orders where idempotency_key = 'key-a3')) = 22500);
select pg_temp.check('order stays paid while the other slice is live',
  (select status from public.orders where idempotency_key = 'key-a3') = 'paid');

-- ---------------------------------------------------------------------------------------------
-- 7. Payment webhooks: exactly once
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-0000000000a2');
set local role authenticated;
insert into public.cart_items (product_id, quantity) values ('e0000000-0000-4000-8000-000000000002', 1);
select public.checkout('key-b2', null);
reset role;
do $$
declare
  v_order uuid := (select id from public.orders where idempotency_key = 'key-b2');
  v_one   jsonb;
  v_two   jsonb;
begin
  perform pg_temp.check('record payment reference', public.store_record_payment_reference(v_order, 'mock_' || v_order) ->> 'paymentReference' = 'mock_' || v_order);
  perform pg_temp.check('a second reference never overwrites the first',
    public.store_record_payment_reference(v_order, 'other') ->> 'paymentReference' = 'mock_' || v_order);
  v_one := public.store_apply_payment_event('mock', 'evt_1', 'payment.succeeded', 'succeeded', null, 'mock_' || v_order, '{"id":"evt_1"}');
  v_two := public.store_apply_payment_event('mock', 'evt_1', 'payment.succeeded', 'succeeded', null, 'mock_' || v_order, '{"id":"evt_1"}');
  perform pg_temp.check('first delivery applied', (v_one ->> 'duplicate')::boolean = false
    and (select status from public.orders where id = v_order) = 'paid');
  perform pg_temp.check('redelivery is a no-op', (v_two ->> 'duplicate')::boolean = true
    and (select count(*) from private.payment_events where event_id = 'evt_1') = 1);
  v_one := public.store_apply_payment_event('mock', 'evt_2', 'payment.failed', 'failed', v_order, null, '{}');
  perform pg_temp.check('a late failure does not cancel a paid order', (select status from public.orders where id = v_order) = 'paid');
end
$$;
select pg_temp.expect_error('unresolvable event answers 409 and is not recorded',
  $$select public.store_apply_payment_event('mock', 'evt_x', 'payment.succeeded', 'succeeded', null, 'nope', '{}')$$, 'PT409');
select pg_temp.check('nothing recorded for the unresolvable event', not exists (select 1 from private.payment_events where event_id = 'evt_x'));
select pg_temp.expect_error('events for another provider are rejected',
  $$select public.store_apply_payment_event('tap', 'evt_t', 'x', 'ignored', null, null, '{}')$$, 'PT404');

-- ---------------------------------------------------------------------------------------------
-- 8. Unpaid-order expiry
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_order uuid;
begin
  update public.products set stock = stock - 2 where id = 'e0000000-0000-4000-8000-000000000003';
  insert into public.orders (buyer_id, subtotal_minor, shipping_minor, total_minor, currency, idempotency_key, payment_provider, created_at)
  values ('c0000000-0000-4000-8000-0000000000a2', 6000, 2500, 8500, 'JOD', 'old', 'mock', now() - interval '31 minutes')
  returning id into v_order;
  insert into public.order_items (order_id, product_id, seller_id, kind, title, unit_price_minor, quantity)
  values (v_order, 'e0000000-0000-4000-8000-000000000003', 'd0000000-0000-4000-8000-0000000000b2', 'physical', 'P3', 3000, 2);
  insert into public.order_fulfillments (order_id, seller_id, subtotal_minor, currency)
  values (v_order, 'd0000000-0000-4000-8000-0000000000b2', 6000, 'JOD');

  perform pg_temp.check('expiry cancels exactly the stale order', private.expire_pending_orders(100) = 1);
  perform pg_temp.check('expired order cancelled, stock back',
    (select status from public.orders where id = v_order) = 'cancelled'
    and (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000003') = 4);
  perform pg_temp.check('a fresh pending order is not expired',
    (select status from public.orders where idempotency_key = 'key-a1') = 'delivered');
end
$$;
select pg_temp.expect_error('paying an expired order is 409',
  $$select public.store_mark_order_paid((select id from public.orders where idempotency_key = 'old'))$$, 'PT409');

-- ---------------------------------------------------------------------------------------------
-- 9. StoreKit entitlements: idempotent per originalTransactionId
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_tx  jsonb := '{"originalTransactionId":"1000","transactionId":"1000","productId":"com.dalil.pro.monthly",
                   "purchaseDate":"2026-11-01T00:00:00Z","originalPurchaseDate":"2026-11-01T00:00:00Z",
                   "expiresDate":"2099-12-01T00:00:00Z","environment":"Sandbox",
                   "appAccountToken":"c0000000-0000-4000-8000-0000000000a1"}';
  v_res jsonb;
begin
  v_res := public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a1', v_tx);
  perform pg_temp.check('grant returns the active entitlement', jsonb_array_length(v_res) = 1
    and v_res #>> '{0,appStoreProductId}' = 'com.dalil.pro.monthly');
  v_res := public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a1', v_tx);
  perform pg_temp.check('duplicate transaction is a no-op',
    (select count(*) from public.entitlements where original_transaction_id = '1000') = 1
    and (select count(*) from private.app_store_transactions where transaction_id = '1000') = 1);
  -- An older replay never rolls the expiry back.
  v_res := public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a1',
    v_tx || '{"transactionId":"0999","purchaseDate":"2026-10-01T00:00:00Z","expiresDate":"2026-11-01T00:00:00Z"}');
  perform pg_temp.check('older transaction does not roll back expires_at',
    (select expires_at from public.entitlements where original_transaction_id = '1000') = '2099-12-01T00:00:00Z');
end
$$;
select pg_temp.expect_error('appAccountToken of another user is 403',
  $$select public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a2',
    '{"originalTransactionId":"2000","transactionId":"2000","productId":"com.dalil.guide.amman.food",
      "purchaseDate":"2026-11-01T00:00:00Z","environment":"Sandbox","appAccountToken":"c0000000-0000-4000-8000-0000000000a1"}')$$,
  'PT403');
select pg_temp.expect_error('a purchase linked to another account is 409',
  $$select public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a2',
    '{"originalTransactionId":"1000","transactionId":"1001","productId":"com.dalil.pro.monthly",
      "purchaseDate":"2026-12-01T00:00:00Z","environment":"Sandbox"}')$$, 'PT409');
select pg_temp.expect_error('unknown product is 422',
  $$select public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a1',
    '{"originalTransactionId":"3000","transactionId":"3000","productId":"com.other.app",
      "purchaseDate":"2026-11-01T00:00:00Z","environment":"Sandbox"}')$$, 'PT422');

select pg_temp.login('c0000000-0000-4000-8000-0000000000a1');
set local role authenticated;
select pg_temp.check('A owns Dalil Pro (is_owned computed field)',
  (select public.is_owned(p) from public.products p where app_store_product_id = 'com.dalil.pro.monthly'));
select pg_temp.check('A sees 1 active entitlement', (select count(*) from public.active_entitlements) = 1);
select pg_temp.expect_error('A cannot grant itself an entitlement',
  $$insert into public.entitlements (user_id, product_id, app_store_product_id, original_transaction_id, transaction_id, purchased_at, latest_purchase_at, environment)
    values ('c0000000-0000-4000-8000-0000000000a1', '1ebaee36-7dfb-4227-be5e-5fa27cf9ab2a', 'x', 'y', 'y', now(), now(), 'Sandbox')$$, '42501');
select pg_temp.expect_error('A cannot call the grant RPC', $$select public.store_grant_apple_entitlement('c0000000-0000-4000-8000-0000000000a1', '{}')$$, '42501');
reset role;

select pg_temp.login('c0000000-0000-4000-8000-0000000000a2');
set local role authenticated;
select pg_temp.check('B does not see A''s entitlements', (select count(*) from public.entitlements) = 0
  and not (select public.is_owned(p) from public.products p where app_store_product_id = 'com.dalil.pro.monthly'));
reset role;

-- App Store Server Notifications: REFUND revokes; redelivery is a no-op.
do $$
declare
  v_tx  jsonb := '{"originalTransactionId":"1000","transactionId":"1000","productId":"com.dalil.pro.monthly",
                   "purchaseDate":"2026-11-01T00:00:00Z","revocationDate":"2026-11-15T00:00:00Z","environment":"Sandbox"}';
  v_one jsonb;
  v_two jsonb;
begin
  v_one := public.store_apply_app_store_notification('n-1', 'REFUND', null, v_tx, '{}');
  v_two := public.store_apply_app_store_notification('n-1', 'REFUND', null, v_tx, '{}');
  perform pg_temp.check('REFUND notification revokes', v_one ->> 'outcome' = 'revoked'
    and (select revoked_at from public.entitlements where original_transaction_id = '1000') is not null);
  perform pg_temp.check('duplicate notification is a no-op', (v_two ->> 'duplicate')::boolean
    and (select count(*) from private.app_store_notifications where notification_uuid = 'n-1') = 1);
  perform pg_temp.check('revoked entitlement no longer active',
    private.active_entitlements_json('c0000000-0000-4000-8000-0000000000a1') = '[]'::jsonb);
  v_one := public.store_apply_app_store_notification('n-2', 'REFUND_REVERSED', null, v_tx - 'revocationDate', '{}');
  perform pg_temp.check('REFUND_REVERSED restores', v_one ->> 'outcome' = 'restored');
end
$$;

-- ---------------------------------------------------------------------------------------------
-- 10. Account deletion keeps order history
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_paid    uuid := (select id from public.orders where idempotency_key = 'key-a3');
  v_pending uuid;
begin
  -- Seller T deletes their account: its paid slice of key-a3 is cancelled + refunded, products go.
  delete from auth.users where id = 'c0000000-0000-4000-8000-0000000000b2';
  perform pg_temp.check('seller deletion cancels its paid slice with a refund',
    (select count(*) from public.order_fulfillments where order_id = v_paid and seller_id is null
       and status = 'cancelled' and refund_status = 'refunded') = 1);
  perform pg_temp.check('order fully cancelled + refunded -> refunded',
    (select status from public.orders where id = v_paid) = 'refunded');
  perform pg_temp.check('order lines keep their snapshot without product / seller',
    exists (select 1 from public.order_items where order_id = v_paid and title = 'P3' and product_id is null and seller_id is null));

  -- Buyer B (pending order + delivered history) deletes their account.
  insert into public.cart_items (user_id, product_id, quantity)
  values ('c0000000-0000-4000-8000-0000000000a2', 'e0000000-0000-4000-8000-000000000001', 1);
  perform set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-0000000000a2","role":"authenticated"}', true);
  v_pending := (public.checkout('key-b3', '{"fullName":"B","phone":"1","line1":"Secret 1","city":"Irbid","country":"JO"}') #>> '{order,id}')::uuid;
  perform pg_temp.check('stock reserved', (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000001') = 4);
  delete from auth.users where id = 'c0000000-0000-4000-8000-0000000000a2';
  perform pg_temp.check('buyer deletion cancels the pending order and restores stock',
    (select status from public.orders where id = v_pending) = 'cancelled'
    and (select stock from public.products where id = 'e0000000-0000-4000-8000-000000000001') = 5);
  perform pg_temp.check('orders survive with buyer_id null and the address redacted',
    (select buyer_id is null and shipping_address = '{"fullName":"","phone":"","line1":"","city":"Irbid","country":"JO"}'::jsonb
     from public.orders where id = v_pending));
end
$$;

-- ---------------------------------------------------------------------------------------------
-- 11. Seller deletion cancels other buyers' unpaid orders containing its slice (20261120003000)
-- ---------------------------------------------------------------------------------------------
do $$
declare
  v_pending uuid;
begin
  insert into public.cart_items (user_id, product_id, quantity)
  values ('c0000000-0000-4000-8000-0000000000a1', 'e0000000-0000-4000-8000-000000000001', 1);
  perform set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
  v_pending := (public.checkout('key-a-seller-gone', '{"fullName":"A","phone":"1","line1":"x","city":"Amman","country":"JO"}') #>> '{order,id}')::uuid;
  perform pg_temp.check('pending order with a slice of seller S', (select status from public.orders where id = v_pending) = 'pendingPayment');
  delete from auth.users where id = 'c0000000-0000-4000-8000-0000000000b1';
  perform pg_temp.check('seller deletion cancels the unpaid order (no seller-less payable slice)',
    (select status from public.orders where id = v_pending) = 'cancelled'
    and not exists (select 1 from public.order_fulfillments where order_id = v_pending and status <> 'cancelled'));
  perform pg_temp.expect_error('the cancelled order can no longer be paid',
    format('select public.store_mark_order_paid(%L)', v_pending), 'PT409');
end
$$;

select 'store_rls_test: all assertions passed' as result;

rollback;
