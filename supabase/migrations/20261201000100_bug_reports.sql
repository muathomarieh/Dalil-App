-- Dalil support: bug reports sent from Settings → Report a Bug.
-- Users insert and read their own reports; admins read all of them. Status is changed by admins in
-- the SQL editor or dashboard (no client write grant on it).

begin;

create table if not exists public.bug_reports (
  id           uuid primary key default gen_random_uuid(),
  -- Defaults to the caller; not insertable by clients (column grants), checked by RLS.
  user_id      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  category     text not null constraint bug_reports_category_check check (
                 category in ('bug', 'crash', 'design', 'content', 'other')
               ),
  title        text not null constraint bug_reports_title_check check (char_length(title) between 3 and 120),
  description  text not null constraint bug_reports_description_check check (char_length(description) between 10 and 2000),
  -- Filled in by the app so a report can be reproduced: "1.0 (1)", "iOS 26.5", "iPhone17,1".
  app_version  text constraint bug_reports_app_version_check check (char_length(app_version) <= 40),
  os_version   text constraint bug_reports_os_version_check check (char_length(os_version) <= 40),
  device_model text constraint bug_reports_device_model_check check (char_length(device_model) <= 60),
  status       text not null default 'open' constraint bug_reports_status_check check (
                 status in ('open', 'in_progress', 'resolved', 'closed')
               ),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

comment on table public.bug_reports is 'Bug reports from the app. Owner inserts/reads own; admins read all.';

-- Admin triage: newest open reports first. Also serves the per-user rate limit (FK index on user_id).
create index if not exists bug_reports_status_created_idx on public.bug_reports (status, created_at desc);
create index if not exists bug_reports_user_created_idx on public.bug_reports (user_id, created_at desc);

drop trigger if exists bug_reports_set_updated_at on public.bug_reports;
create trigger bug_reports_set_updated_at
  before update on public.bug_reports
  for each row execute function private.set_updated_at();

-- Trims text and limits each user to 10 reports per 24 hours, so the table can't be flooded.
create or replace function private.bug_reports_before_insert()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.title := pg_catalog.btrim(new.title);
  new.description := pg_catalog.btrim(new.description);

  if (select pg_catalog.count(*) from public.bug_reports r
      where r.user_id = new.user_id and r.created_at > pg_catalog.now() - interval '24 hours') >= 10 then
    raise exception 'You have sent a lot of reports today. Please try again tomorrow.'
      using errcode = 'PT429', hint = 'rate_limited';
  end if;
  return new;
end;
$$;
revoke execute on function private.bug_reports_before_insert() from public;

drop trigger if exists bug_reports_before_insert on public.bug_reports;
create trigger bug_reports_before_insert
  before insert on public.bug_reports
  for each row execute function private.bug_reports_before_insert();

-- ---------------------------------------------------------------------------------------------
-- RLS and grants
-- ---------------------------------------------------------------------------------------------
alter table public.bug_reports enable row level security;

revoke all on public.bug_reports from anon, authenticated;
grant all on public.bug_reports to service_role;
grant select on public.bug_reports to authenticated;
grant insert (category, title, description, app_version, os_version, device_model) on public.bug_reports to authenticated;

drop policy if exists bug_reports_select_own_or_admin on public.bug_reports;
create policy bug_reports_select_own_or_admin on public.bug_reports for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists bug_reports_insert_own on public.bug_reports;
create policy bug_reports_insert_own on public.bug_reports for insert to authenticated
  with check (user_id = (select auth.uid()));

commit;
