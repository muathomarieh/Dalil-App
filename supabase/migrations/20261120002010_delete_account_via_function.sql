-- Dalil: account deletion goes through the delete-account Edge Function only (API.md §2 DELETE /me).
--
-- public.delete_my_account() (20261120000700_rpc.sql) deletes the auth user but cannot remove the
-- user's Storage objects (Supabase blocks direct storage.objects deletes). Called directly by a
-- client it would leave avatars / post images under `<uid>/` publicly readable forever. The
-- delete-account function instead removes every object under `<uid>/` in every bucket with the
-- service role, then calls auth.admin.deleteUser(uid). That deletes auth.users, which cascades to
-- public.profiles and fires the Store's BEFORE DELETE trigger (20261120001110) in the same
-- transaction, exactly like the RPC did.
--
-- The function is kept (no client depends on dropping it, and dropping is irreversible) but is no
-- longer executable by clients. It stays executable by service_role / postgres for admin use from
-- SQL with a JWT context set; it requires auth.uid(), so it is inert otherwise.

begin;

revoke execute on function public.delete_my_account() from public, anon, authenticated;
grant execute on function public.delete_my_account() to service_role;

comment on function public.delete_my_account() is
  'Deprecated for clients: use the delete-account Edge Function (removes Storage objects, then auth.admin.deleteUser). Not executable by anon / authenticated.';

commit;
