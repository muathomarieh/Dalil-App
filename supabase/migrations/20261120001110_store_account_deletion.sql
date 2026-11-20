-- Dalil Store: account deletion (server AccountDeletion, API.md §2 DELETE /me, §7.3).
--
-- Deleting an auth user cascades to public.profiles. Before that profile row goes, this trigger
-- settles the user's store data in the same transaction:
--   1. their own pendingPayment orders are cancelled and the stock restored;
--   2. as a seller, every `paid` slice is cancelled with a `required` refund and its stock restored
--      (shipped / delivered slices stay: the goods are already on their way). Mock refunds settle
--      at once; real providers via the settle-refunds Edge Function;
--   3. the shipping address of their orders is redacted to city + country.
-- Then the cascades run: cart, seller profile, products and entitlements go; orders and slices
-- stay with buyer_id / seller_id set to NULL, order lines keep their snapshot with product_id /
-- seller_id NULL, so the other side keeps its history.

begin;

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
  for v_order_id in
    select o.id from public.orders o
    where o.buyer_id = old.id and o.status = 'pendingPayment'
    order by o.id
  loop
    perform private.cancel_unpaid_order(v_order_id);
  end loop;

  select sp.id into v_seller_id from public.seller_profiles sp where sp.user_id = old.id;
  if v_seller_id is not null then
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

drop trigger if exists profiles_store_before_delete on public.profiles;
create trigger profiles_store_before_delete
  before delete on public.profiles
  for each row execute function private.store_before_profile_delete();

commit;
