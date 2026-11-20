-- Dalil store: `product-images` bucket for seller logos, covers and listing images.
-- Same layout as the core user buckets: `product-images/<auth.uid()>/<file>`, public-read,
-- object PATHS stored in seller_profiles / products. Only business (seller) or admin accounts
-- may write, and only inside their own folder. delete-account sweeps `<uid>/` in every bucket.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-images', 'product-images', true, 10485760, array['image/jpeg', 'image/png', 'image/heic'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "product images: seller can read own" on storage.objects;
create policy "product images: seller can read own" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "product images: seller can upload" on storage.objects;
create policy "product images: seller can upload" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and (select private.current_user_role()) in ('business', 'admin')
  );

drop policy if exists "product images: seller can update" on storage.objects;
create policy "product images: seller can update" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and (select private.current_user_role()) in ('business', 'admin')
  );

drop policy if exists "product images: seller can delete" on storage.objects;
create policy "product images: seller can delete" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

commit;
