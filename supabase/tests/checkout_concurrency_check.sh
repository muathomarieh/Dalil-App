#!/bin/zsh
# Two-session check that an open checkout blocks a concurrent cart insert for the same buyer
# (migration 20261120003000: private.checkout locks the profile FOR UPDATE).
# Run after the shim, migrations and seeds:  zsh supabase/tests/checkout_concurrency_check.sh <db>
DB=${1:-dalil_review_check}
U=a0000000-0000-4000-8000-000000000001     # seeded traveler
P1=7260a1fe-2e7c-4546-8285-e6d75dbafe87    # seeded physical product
P2=82ded75a-8e11-4588-abaa-177fa84aae58    # seeded physical product of another seller
ADDR='{"fullName":"a","phone":"1","line1":"x","city":"Amman","country":"JO"}'
psql -X -q -v ON_ERROR_STOP=1 -d $DB -c "delete from public.cart_items where user_id = '$U'; insert into public.cart_items (user_id, product_id, quantity) values ('$U', '$P1', 1);" >/dev/null || exit 1
psql -X -q -d $DB -c "begin; select private.checkout('$U', 'concurrency-check', '$ADDR'::jsonb); select pg_sleep(3); rollback;" >/dev/null &
sleep 1
out=$(psql -X -q -d $DB -c "set lock_timeout = '500ms'; insert into public.cart_items (user_id, product_id, quantity) values ('$U', '$P2', 1);" 2>&1)
st=$?
wait
psql -X -q -d $DB -c "delete from public.cart_items where user_id = '$U';" >/dev/null
if [[ $st -ne 0 && $out == *"lock timeout"* ]]; then
  echo "checkout_concurrency_check: OK"
else
  echo "checkout_concurrency_check: FAIL (a cart insert was not blocked by an open checkout)"; exit 1
fi
