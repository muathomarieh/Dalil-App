-- rpc/record_ar_view(experience): the app calls it when an AR experience's model has loaded, so
-- `first-ar` (catalog in 20261204000100) now has a server-side event. Returns true when the
-- achievement was newly granted (50 XP through the usual user_achievements -> award_xp path),
-- false when the caller already had it.
--
-- Trust: like the Photo Challenge, opening AR happens on the device and the server cannot check
-- it; the RPC only acts for auth.uid() and only for existing experiences, and pays once.
-- Errors: PT401 unauthorized (no session), PT404 not_found (unknown experience).
-- Idempotent: `create or replace`.

begin;

create or replace function public.record_ar_view(p_experience_id uuid)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Sign in first.' using errcode = 'PT401', hint = 'unauthorized';
  end if;
  if not exists (select 1 from public.ar_experiences e where e.id = p_experience_id) then
    raise exception 'This AR experience no longer exists.' using errcode = 'PT404', hint = 'not_found';
  end if;
  return private.grant_achievement_by_slug(v_uid, 'first-ar');
end;
$$;

revoke execute on function public.record_ar_view(uuid) from public, anon;
grant execute on function public.record_ar_view(uuid) to authenticated, service_role;

commit;
