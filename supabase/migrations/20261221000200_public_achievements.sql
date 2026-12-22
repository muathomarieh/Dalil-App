-- Public profiles: any signed-in user may see which achievements another user has earned, as they
-- can already see that user's profile, posts, comments, and reviews. Writes stay admin only, and
-- anonymous callers still have no grant on the table.
-- Idempotent: `drop ... if exists`.

begin;

drop policy if exists user_achievements_select_own on public.user_achievements;
drop policy if exists user_achievements_select_authenticated on public.user_achievements;
create policy user_achievements_select_authenticated on public.user_achievements for select to authenticated
  using (true);

commit;
