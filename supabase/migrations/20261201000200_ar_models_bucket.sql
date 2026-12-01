-- AR models bucket: the .usdz files behind ar_experiences rows with model_kind = 'remote'.
-- Public-read (served by URL, downloaded once and cached on the phone by ARModelLoader), max 25 MB.
-- Admin-managed like place-images: the three write policies from
-- 20261120003010_review_storage_policy_consolidation.sql are recreated with 'ar-models' added;
-- everything else in them is unchanged. No SELECT policy, so nobody can list the bucket.
-- Browsers label .usdz differently, so the allowed types cover the usual ones.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ar-models', 'ar-models', true, 26214400,
        array['model/vnd.usdz+zip', 'model/vnd.pixar.usd', 'model/usd', 'application/octet-stream'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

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
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin()))
  );

drop policy if exists "dalil buckets: update" on storage.objects;
create policy "dalil buckets: update" on storage.objects
  for update to authenticated
  using (
    (
      bucket_id in ('avatars', 'post-images', 'product-images')
      and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin()))
  )
  with check (
    (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and (
        bucket_id in ('avatars', 'post-images')
        or (bucket_id = 'product-images' and (select private.current_user_role()) in ('business', 'admin'))
      )
    )
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin()))
  );

drop policy if exists "dalil buckets: delete" on storage.objects;
create policy "dalil buckets: delete" on storage.objects
  for delete to authenticated
  using (
    (
      bucket_id in ('avatars', 'post-images', 'product-images')
      and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    or (bucket_id in ('place-images', 'ar-models') and (select private.is_admin()))
  );

commit;
