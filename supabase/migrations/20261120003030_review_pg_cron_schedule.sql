-- Review fix: make the unpaid-order expiry schedule reliable on Supabase (see docs/database/REVIEW.md).
--
-- The guard in 20261120001100 read current_setting('shared_preload_libraries'), which only
-- superusers / pg_read_all_settings members may read, and swallowed every error. Run as the
-- `postgres` migration role it could fail and only raise a NOTICE: no job, so unpaid orders would
-- never expire and their stock stay reserved.
--
-- Now: on a Supabase database (the supabase_admin role exists; hosted and the CLI stack both have
-- pg_cron preloaded) the extension is enabled the documented way and the job is (re)scheduled,
-- and any failure aborts the migration. Elsewhere (the plain-Postgres verification shim) it only
-- raises a notice. cron.schedule() with an existing job name updates that job, so this is
-- idempotent and safe after the earlier block.

do $cron$
begin
  if exists (select 1 from pg_catalog.pg_roles where rolname = 'supabase_admin') then
    create extension if not exists pg_cron with schema pg_catalog;
    perform cron.schedule('dalil-expire-pending-orders', '* * * * *', 'select private.expire_pending_orders(100)');
  else
    raise notice 'Not a Supabase database: pg_cron job dalil-expire-pending-orders not scheduled.';
  end if;
end
$cron$;
