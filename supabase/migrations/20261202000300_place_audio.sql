-- Spoken narration of a place's description ("Listen" in the place details), English and Arabic.
--
-- 1. Bucket `place-audio`: public-read MP3s (served by URL, streamed by AVPlayer), max 10 MB.
--    Admin-managed like place-images / ar-models: the three write policies from
--    20261201000200_ar_models_bucket.sql are recreated with 'place-audio' added; everything else
--    in them is unchanged. No SELECT policy, so nobody can list the bucket.
--    Object names: <place slug>/narration.<en|ar>.mp3.
-- 2. places.narration_url_en / narration_url_ar: full public URLs of those files (like
--    ar_experiences.model_reference, because the player takes a URL). Null = no narration; the app
--    falls back to English when the Arabic one is missing and hides the control when both are.

begin;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('place-audio', 'place-audio', true, 10485760, array['audio/mpeg'])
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
    or (bucket_id in ('place-images', 'ar-models', 'place-audio') and (select private.is_admin()))
  );

drop policy if exists "dalil buckets: update" on storage.objects;
create policy "dalil buckets: update" on storage.objects
  for update to authenticated
  using (
    (
      bucket_id in ('avatars', 'post-images', 'product-images')
      and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    or (bucket_id in ('place-images', 'ar-models', 'place-audio') and (select private.is_admin()))
  )
  with check (
    (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and (
        bucket_id in ('avatars', 'post-images')
        or (bucket_id = 'product-images' and (select private.current_user_role()) in ('business', 'admin'))
      )
    )
    or (bucket_id in ('place-images', 'ar-models', 'place-audio') and (select private.is_admin()))
  );

drop policy if exists "dalil buckets: delete" on storage.objects;
create policy "dalil buckets: delete" on storage.objects
  for delete to authenticated
  using (
    (
      bucket_id in ('avatars', 'post-images', 'product-images')
      and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    or (bucket_id in ('place-images', 'ar-models', 'place-audio') and (select private.is_admin()))
  );

alter table public.places
  add column if not exists narration_url_en text
    constraint places_narration_url_en_check check (narration_url_en ~ '^https?://'),
  add column if not exists narration_url_ar text
    constraint places_narration_url_ar_check check (narration_url_ar ~ '^https?://');

comment on column public.places.narration_url_en is 'Public URL of the English narration MP3 (place-audio bucket); null = none.';
comment on column public.places.narration_url_ar is 'Public URL of the Arabic narration MP3; null = the app falls back to English.';

commit;
