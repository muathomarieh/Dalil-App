-- Dalil Store: unpaid-order expiry (server PendingOrderExpiry / OrderTransitions.expireUnpaid).
--
-- private.expire_pending_orders() cancels pendingPayment orders older than
-- private.store_settings.order_payment_timeout (30 min) and restores their stock. Orders are
-- claimed with FOR UPDATE SKIP LOCKED, so concurrent runs never block each other or cancel twice,
-- and an order being paid right now (row locked by mark_order_paid) is skipped this round.
-- Paying an expired order afterwards answers 409.
--
-- Scheduling: pg_cron every minute on Supabase (enable the extension in the dashboard or let the
-- guarded block below do it). Locally pg_cron is usually not installed (it needs
-- shared_preload_libraries), so the block only raises a notice. Manual / Edge alternative:
-- `select public.store_expire_pending_orders();` with the service role.
-- The guard below can fail silently as a non-superuser (it reads shared_preload_libraries);
-- 20261120003030_review_pg_cron_schedule.sql schedules the job reliably on Supabase.

begin;

create or replace function private.expire_pending_orders(p_limit integer default 100)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_cutoff  timestamptz := now() - (select s.order_payment_timeout from private.store_settings s where s.id);
  v_order   uuid;
  v_expired integer := 0;
begin
  while v_expired < coalesce(p_limit, 100) loop
    select o.id into v_order
    from public.orders o
    where o.status = 'pendingPayment' and o.created_at < v_cutoff
    order by o.created_at, o.id
    limit 1
    for update skip locked;
    exit when not found;
    perform private.cancel_locked_unpaid(v_order);
    v_expired := v_expired + 1;
  end loop;
  return v_expired;
end;
$$;
revoke execute on function private.expire_pending_orders(integer) from public;

create or replace function public.store_expire_pending_orders()
returns integer
language sql
security definer
set search_path = ''
as $$
  select private.expire_pending_orders(100)
$$;
revoke execute on function public.store_expire_pending_orders() from public, anon, authenticated;
grant execute on function public.store_expire_pending_orders() to service_role;

commit;

-- Schedule with pg_cron where it is available and preloaded (Supabase). Never required locally.
do $cron$
begin
  if exists (select 1 from pg_catalog.pg_available_extensions where name = 'pg_cron')
     and pg_catalog.current_setting('shared_preload_libraries', true) like '%pg_cron%' then
    create extension if not exists pg_cron;
    perform cron.schedule('dalil-expire-pending-orders', '* * * * *', 'select private.expire_pending_orders(100)');
  else
    raise notice 'pg_cron not available: schedule private.expire_pending_orders() manually (see NOTES_STORE.md).';
  end if;
exception when others then
  raise notice 'pg_cron scheduling skipped: %', sqlerrm;
end
$cron$;
