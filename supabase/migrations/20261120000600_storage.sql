-- Dalil core: storage buckets and object policies (replaces API.md §6 POST /uploads).
-- The app uploads directly with supabase-js / supabase-swift to `<bucket>/<auth.uid()>/<file>`
-- and stores the object PATH (not a URL) in profiles.avatar_path / posts.image_paths.
-- Buckets are public-read (images are shown to anonymous users), max 10 MB, jpeg/png/heic.
-- `product-images` is created by 20261120002020_product_images_bucket.sql. The policies below
-- were merged into one per action by 20261120003010_review_storage_policy_consolidation.sql.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars',      'avatars',      true, 10485760, array['image/jpeg', 'image/png', 'image/heic']),
  ('post-images',  'post-images',  true, 10485760, array['image/jpeg', 'image/png', 'image/heic']),
  ('place-images', 'place-images', true, 10485760, array['image/jpeg', 'image/png', 'image/heic'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- User buckets: the first path segment must be the caller's id.
-- No broad SELECT policy: public buckets are served by URL without one, and a SELECT policy for
-- everyone would let anyone list every user's files. Owners may list / overwrite their own.
drop policy if exists "user images: owner can read" on storage.objects;
create policy "user images: owner can read" on storage.objects
  for select to authenticated
  using (
    bucket_id in ('avatars', 'post-images')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "user images: owner can upload" on storage.objects;
create policy "user images: owner can upload" on storage.objects
  for insert to authenticated
  with check (
    bucket_id in ('avatars', 'post-images')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "user images: owner can update" on storage.objects;
create policy "user images: owner can update" on storage.objects
  for update to authenticated
  using (
    bucket_id in ('avatars', 'post-images')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id in ('avatars', 'post-images')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "user images: owner can delete" on storage.objects;
create policy "user images: owner can delete" on storage.objects
  for delete to authenticated
  using (
    bucket_id in ('avatars', 'post-images')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Place images: admin-managed.
drop policy if exists "place images: admin can upload" on storage.objects;
create policy "place images: admin can upload" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'place-images' and (select private.is_admin()));

drop policy if exists "place images: admin can update" on storage.objects;
create policy "place images: admin can update" on storage.objects
  for update to authenticated
  using (bucket_id = 'place-images' and (select private.is_admin()))
  with check (bucket_id = 'place-images' and (select private.is_admin()));

drop policy if exists "place images: admin can delete" on storage.objects;
create policy "place images: admin can delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'place-images' and (select private.is_admin()));

commit;
