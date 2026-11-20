-- Storage policies for the product-images bucket. Run after migrations + seeds.
-- Seed users: traveler a0000000-…0001, business a0000000-…0002.

begin;

-- Business user can upload into their own folder.
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
set local role authenticated;
insert into storage.objects (bucket_id, name) values ('product-images', 'a0000000-0000-4000-8000-000000000002/logo.jpg');

-- ...but not into someone else's folder.
do $$
begin
  insert into storage.objects (bucket_id, name) values ('product-images', 'a0000000-0000-4000-8000-000000000001/x.jpg');
  raise exception 'storage_test: business wrote into another user''s folder';
exception when insufficient_privilege then null;
end $$;

-- Traveler (not a seller) cannot upload product images, even in their own folder.
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
do $$
begin
  insert into storage.objects (bucket_id, name) values ('product-images', 'a0000000-0000-4000-8000-000000000001/x.jpg');
  raise exception 'storage_test: traveler uploaded a product image';
exception when insufficient_privilege then null;
end $$;

-- Traveler cannot see the seller's objects through the API.
do $$
begin
  if exists (select 1 from storage.objects where bucket_id = 'product-images') then
    raise exception 'storage_test: traveler can list seller objects';
  end if;
end $$;

do $$ begin raise notice 'storage_test: OK'; end $$;
rollback;
