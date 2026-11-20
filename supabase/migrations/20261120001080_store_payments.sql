-- Dalil Store: payment provider bookkeeping (server PaymentProvider / PaymentWebhooksController /
-- OrderRefunds). The provider itself (mock, disabled, later Tap / HyperPay) lives in the Edge
-- Functions (supabase/functions/_shared/payments); these RPCs are what they call, with the
-- service role only. EXECUTE is revoked from anon and authenticated on every one of them.
--
--   store_record_payment_reference  checkout: store the created provider payment (first writer wins)
--   store_mark_order_paid           confirm-payment: pendingPayment -> paid
--   store_cancel_unpaid_order       confirm-payment declined: pendingPayment -> cancelled
--   store_apply_payment_event       webhook: log + apply exactly once (unique provider, event_id)
--   store_pending_refunds           settle-refunds: slices with refund_status = required
--   store_mark_slice_refunded       settle-refunds: required -> refunded

begin;

-- Every webhook event a provider delivered. Inserting the row and applying the event happen in
-- one transaction, so redeliveries are no-ops. Internal: not exposed through PostgREST.
create table if not exists private.payment_events (
  id         uuid primary key default gen_random_uuid(),
  provider   text not null,
  event_id   text not null constraint payment_events_event_id_check check (char_length(event_id) between 1 and 255),
  type       text not null,
  order_id   uuid references public.orders (id) on delete restrict,
  payload    jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint payment_events_provider_event_key unique (provider, event_id)
);
comment on table private.payment_events is 'Payment webhook log; unique (provider, event_id) makes redeliveries no-ops.';

create index if not exists payment_events_order_id_idx on private.payment_events (order_id) where order_id is not null;

alter table private.payment_events enable row level security;
revoke all on private.payment_events from public, anon, authenticated;

drop trigger if exists payment_events_set_updated_at on private.payment_events;
create trigger payment_events_set_updated_at
  before update on private.payment_events
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- Service-role RPCs
-- ---------------------------------------------------------------------------------------------

-- Stores the created payment reference unless one is already stored (two racing replays: the
-- first writer wins). Returns { paymentReference, status } as stored.
create or replace function public.store_record_payment_reference(p_order_id uuid, p_reference text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if p_reference is null or pg_catalog.btrim(p_reference) = '' then
    perform private.raise_api('bad_request', 'A payment reference is required.');
  end if;
  update public.orders set payment_reference = p_reference
  where id = p_order_id and payment_reference is null;

  select pg_catalog.jsonb_strip_nulls(pg_catalog.jsonb_build_object(
           'paymentReference', o.payment_reference, 'status', o.status))
    into v_result
  from public.orders o where o.id = p_order_id;
  if v_result is null then
    perform private.raise_api('not_found', 'Order not found.');
  end if;
  return v_result;
end;
$$;

-- pendingPayment -> paid: 'markedPaid' | 'alreadyPaid'; 409 when cancelled / refunded.
create or replace function public.store_mark_order_paid(p_order_id uuid)
returns text
language sql
security definer
set search_path = ''
as $$
  select private.mark_order_paid(p_order_id)
$$;

-- pendingPayment -> cancelled (declined payment), stock restored. false when not pending.
create or replace function public.store_cancel_unpaid_order(p_order_id uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select private.cancel_unpaid_order(p_order_id)
$$;

-- POST /webhooks/payments/:provider after the Edge Function verified the signature.
-- p_outcome: succeeded | failed | ignored. Returns { received: true, duplicate: Bool }.
-- The order is resolved by the order id the provider echoes back first, then by the payment
-- reference. An unresolvable non-ignored event is NOT recorded: 409 so the provider retries.
create or replace function public.store_apply_payment_event(
  p_provider text, p_event_id text, p_type text, p_outcome text,
  p_order_id uuid, p_payment_reference text, p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order_id uuid;
  v_inserted uuid;
begin
  if p_provider is distinct from private.payment_provider() or p_provider = 'disabled' then
    perform private.raise_api('not_found', 'Unknown payment provider.');
  end if;
  if p_outcome not in ('succeeded', 'failed', 'ignored') then
    perform private.raise_api('bad_request', 'Unknown payment event outcome.');
  end if;
  if p_event_id is null or pg_catalog.btrim(p_event_id) = '' then
    perform private.raise_api('bad_request', 'Webhook event id is required.');
  end if;

  if p_order_id is not null then
    select o.id into v_order_id from public.orders o
    where o.id = p_order_id and o.payment_provider = p_provider;
  end if;
  if v_order_id is null and p_payment_reference is not null then
    select o.id into v_order_id from public.orders o
    where o.payment_provider = p_provider and o.payment_reference = p_payment_reference;
  end if;
  if v_order_id is null and p_outcome <> 'ignored' then
    perform private.raise_api('conflict', 'Unknown payment; retry later.');
  end if;

  insert into private.payment_events (provider, event_id, type, order_id, payload)
  values (p_provider, p_event_id, coalesce(p_type, ''), v_order_id, coalesce(p_payload, '{}'::jsonb))
  on conflict (provider, event_id) do nothing
  returning id into v_inserted;

  if v_inserted is null then
    return pg_catalog.jsonb_build_object('received', true, 'duplicate', true);
  end if;

  if v_order_id is not null then
    if p_outcome = 'succeeded' then
      begin
        perform private.mark_order_paid(v_order_id);
      exception when sqlstate 'PT409' then
        -- Paid after cancellation (e.g. expired): money must go back. Acknowledged and logged;
        -- see NOTES_STORE.md (manual refund).
        raise warning 'Payment succeeded for closed order %: refund required', v_order_id;
      end;
    elsif p_outcome = 'failed' then
      perform private.cancel_unpaid_order(v_order_id);
    end if;
  end if;
  return pg_catalog.jsonb_build_object('received', true, 'duplicate', false);
end;
$$;

-- Refunds waiting for the active provider (refund_status = required), oldest first.
create or replace function public.store_pending_refunds(p_limit integer default 50)
returns table (
  slice_id uuid, order_id uuid, amount_minor bigint, currency text,
  payment_provider text, payment_reference text)
language sql
stable
security definer
set search_path = ''
as $$
  select f.id, f.order_id, f.refund_minor, o.currency, o.payment_provider, o.payment_reference
  from public.order_fulfillments f
  join public.orders o on o.id = f.order_id
  where f.refund_status = 'required'
  order by f.updated_at, f.id
  limit least(greatest(coalesce(p_limit, 50), 1), 500)
$$;

-- required -> refunded once the provider confirmed the refund. false for any other state.
create or replace function public.store_mark_slice_refunded(p_slice_id uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  select private.mark_slice_refunded(p_slice_id)
$$;

revoke execute on function public.store_record_payment_reference(uuid, text) from public, anon, authenticated;
revoke execute on function public.store_mark_order_paid(uuid) from public, anon, authenticated;
revoke execute on function public.store_cancel_unpaid_order(uuid) from public, anon, authenticated;
revoke execute on function public.store_apply_payment_event(text, text, text, text, uuid, text, jsonb) from public, anon, authenticated;
revoke execute on function public.store_pending_refunds(integer) from public, anon, authenticated;
revoke execute on function public.store_mark_slice_refunded(uuid) from public, anon, authenticated;

grant execute on function public.store_record_payment_reference(uuid, text) to service_role;
grant execute on function public.store_mark_order_paid(uuid) to service_role;
grant execute on function public.store_cancel_unpaid_order(uuid) to service_role;
grant execute on function public.store_apply_payment_event(text, text, text, text, uuid, text, jsonb) to service_role;
grant execute on function public.store_pending_refunds(integer) to service_role;
grant execute on function public.store_mark_slice_refunded(uuid) to service_role;

commit;
