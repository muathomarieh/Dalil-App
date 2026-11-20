-- Review fix: one permissive policy per action on storage.objects (see docs/database/REVIEW.md).
--
-- 20261120000600 (avatars / post-images / place-images) and 20261120002020 (product-images) left
-- two or three permissive policies for `authenticated` on every action. Postgres evaluates every
-- permissive policy of a command and ORs them, so each storage request paid for all of them (the
-- Supabase performance advisor's "multiple permissive policies" warning). The rules are unchanged:
--   avatars, post-images: own folder `<uid>/` (read / write / delete)
--   product-images:       own folder; writing needs app role business or admin
--   place-images:         admins write; nobody lists (public bucket, served by URL)
-- No SELECT policy for anon / other users: public buckets are served by URL without one.

begin;

drop policy if exists "user images: owner can read"        on storage.objects;
drop policy if exists "user images: owner can upload"      on storage.objects;
drop policy if exists "user images: owner can update"      on storage.objects;
drop policy if exists "user images: owner can delete"      on storage.objects;
drop policy if exists "place images: admin can upload"     on storage.objects;
drop policy if exists "place images: admin can update"     on storage.objects;
drop policy if exists "place images: admin can delete"     on storage.objects;
drop policy if exists "product images: seller can read own" on storage.objects;
drop policy if exists "product images: seller can upload"  on storage.objects;
drop policy if exists "product images: seller can update"  on storage.objects;
drop policy if exists "product images: seller can delete"  on storage.objects;

drop policy if exists "dalil buckets: select own" on storage.objects;
create policy "dalil buckets: select own" on storage.objects
  for select to authenticated
  using (
    bucket_id in ('avatars', 'post-images', 'product-images')
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "dalil buckets: insert" on storage.objects;
create policy "dalil buckets: insert" on storage.objects
  for insert to authenticated
  with check (
    (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and (
        bucket_id in ('avatars', 'post-images')
        or (bucket_id = 'product-images' and (select private.current_user_role()) in ('business', 'admin'))
      )
    )
    or (bucket_id = 'place-images' and (select private.is_admin()))
  );

drop policy if exists "dalil buckets: update" on storage.objects;
create policy "dalil buckets: update" on storage.objects
  for update to authenticated
  using (
    (
      bucket_id in ('avatars', 'post-images', 'product-images')
      and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    or (bucket_id = 'place-images' and (select private.is_admin()))
  )
  with check (
    (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and (
        bucket_id in ('avatars', 'post-images')
        or (bucket_id = 'product-images' and (select private.current_user_role()) in ('business', 'admin'))
      )
    )
    or (bucket_id = 'place-images' and (select private.is_admin()))
  );

drop policy if exists "dalil buckets: delete" on storage.objects;
create policy "dalil buckets: delete" on storage.objects
  for delete to authenticated
  using (
    (
      bucket_id in ('avatars', 'post-images', 'product-images')
      and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    or (bucket_id = 'place-images' and (select private.is_admin()))
  );

commit;
