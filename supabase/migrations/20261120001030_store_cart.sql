-- Dalil Store: the cart (API.md §7.4) — physical goods and experiences only.
--
-- Plain table access under RLS, own rows only:
--   GET    /me/cart                 select *, products(*) from cart_items order by created_at, product_id
--   PUT    /me/cart/items/:id {q}   upsert (product_id, quantity) on conflict (user_id, product_id)
--   PUT ... {quantity: 0}           delete where product_id = :id
--   DELETE /me/cart                 delete (all own rows)
-- The validation trigger rejects digital items (IAP only), inactive products, over-stock quantities
-- and a second currency with 422 `validation_failed`, whoever writes the row.

begin;

create table if not exists public.cart_items (
  user_id    uuid not null default auth.uid()
               references public.profiles (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  quantity   integer not null
               constraint cart_items_quantity_check check (quantity between 1 and 99),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

comment on table public.cart_items is 'Shopping cart lines (API.md CartItem). Never contains digital items.';

create index if not exists cart_items_product_id_idx on public.cart_items (product_id);

create or replace function private.validate_cart_item()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_product public.products;
begin
  select * into v_product from public.products p where p.id = new.product_id;
  if not found then
    perform private.raise_api('not_found', 'Product not found.');
  end if;
  if v_product.kind = 'digital' then
    perform private.raise_api('validation_failed',
      'Digital items are bought in the app with In-App Purchase, not through the cart.');
  end if;
  if not v_product.is_active then
    perform private.raise_api('validation_failed', 'This product is no longer available.');
  end if;
  if v_product.stock is not null and new.quantity > v_product.stock then
    perform private.raise_api('validation_failed', case when v_product.stock = 0
      then 'This product is sold out.'
      else pg_catalog.format('Only %s left in stock.', v_product.stock) end);
  end if;
  if exists (
    select 1
    from public.cart_items c
    join public.products p on p.id = c.product_id
    where c.user_id = new.user_id and c.product_id <> new.product_id and p.currency <> v_product.currency
  ) then
    perform private.raise_api('validation_failed',
      'Your cart already contains items in another currency. One currency per order.');
  end if;
  return new;
end;
$$;
revoke execute on function private.validate_cart_item() from public;

drop trigger if exists cart_items_validate on public.cart_items;
create trigger cart_items_validate
  before insert or update of product_id, quantity on public.cart_items
  for each row execute function private.validate_cart_item();

drop trigger if exists cart_items_set_updated_at on public.cart_items;
create trigger cart_items_set_updated_at
  before update on public.cart_items
  for each row execute function private.set_updated_at();

alter table public.cart_items enable row level security;

revoke all on public.cart_items from anon, authenticated;
grant all on public.cart_items to service_role;
grant select, delete on public.cart_items to authenticated;
grant insert (user_id, product_id, quantity) on public.cart_items to authenticated;
-- product_id is listed because a PostgREST upsert sets every payload column on conflict.
grant update (product_id, quantity) on public.cart_items to authenticated;

drop policy if exists cart_items_select_own on public.cart_items;
create policy cart_items_select_own on public.cart_items
  for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists cart_items_insert_own on public.cart_items;
create policy cart_items_insert_own on public.cart_items
  for insert to authenticated with check (user_id = (select auth.uid()));

drop policy if exists cart_items_update_own on public.cart_items;
create policy cart_items_update_own on public.cart_items
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists cart_items_delete_own on public.cart_items;
create policy cart_items_delete_own on public.cart_items
  for delete to authenticated using (user_id = (select auth.uid()));

commit;
