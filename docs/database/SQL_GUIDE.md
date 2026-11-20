# SQL guide: the statements Dalil uses, and why

A walk-through of the SQL patterns in `supabase/migrations/`, each with a real snippet. Read it top to
bottom once; later use it as a reference when writing a new migration.

## 1. create table with constraints

```sql
create table if not exists public.cart_items (
  user_id    uuid not null default auth.uid()
               references public.profiles (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  quantity   integer not null
               constraint cart_items_quantity_check check (quantity between 1 and 99),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
```

What each piece does:

- `not null` everywhere unless null has a meaning. A nullable column is a question every reader must answer.
- `default auth.uid()`: the client never sends `user_id`; the database fills in the caller. Combined with
  no column grant on `user_id` for updates, nobody can write a row for someone else.
- `references ... on delete cascade`: a foreign key. The `on delete` choice is always explicit:
  - `cascade` for things the parent owns (a cart dies with its user),
  - `set null` for optional links that must survive (`orders.buyer_id`: the seller keeps the order),
  - `restrict` for history (`order_items.order_id`: an order with lines can never be deleted).
- `primary key (user_id, product_id)`: a composite key. One row per user and product, so "add to cart
  twice" is an upsert, not a duplicate.
- Named constraints (`constraint cart_items_quantity_check`) give readable errors and let a later
  migration drop them by name.
- `timestamptz`, never `timestamp`: stores an absolute instant, so time zones cannot corrupt it.

`if not exists` makes re-running the migration harmless on a database that already has the table.

## 2. Check constraints for business rules

A check constraint is a rule the row must satisfy, enforced for **every** writer (app, service role,
SQL editor). Dalil puts the App Store rules there:

```sql
constraint products_digital_is_dalil_iap check (
  (kind = 'digital') = (seller_id is null and app_store_product_id is not null)
),
constraint products_stock_physical_only check (kind = 'physical' or stock is null),
```

Read the first as: "being digital" and "having no seller but an App Store id" are either both true or
both false. A boolean `=` between two conditions is a compact way to write "if and only if".

Another pattern: a check that ties several columns together.

```sql
constraint orders_total_is_sum check (total_minor = subtotal_minor + shipping_minor),
constraint profiles_role_matches_type check (role = 'admin' or role = lower(user_type))
```

Why `text` + `check` instead of `create type ... as enum`: adding a value to a check is a simple
drop-and-add in a new migration; changing an enum is awkward and cannot run inside every transaction.

Checks give SQLSTATE `23514`. For friendlier messages Dalil also validates in a trigger first
(section 6) and keeps the check as the last line of defence.

## 3. Generated columns

A generated column is computed from other columns of the same row and stored. The client cannot write
it and it can never disagree with its inputs.

```sql
level         integer generated always as (greatest(1, current_xp / 100)) stored,
next_level_xp integer generated always as ((greatest(1, current_xp / 100) + 1) * 100) stored,
```

The levelling rule lives in one place; changing XP is enough. Same idea for sort keys PostgREST cannot
compute on the fly:

```sql
popularity double precision generated always as (rating * review_count) stored,
```

and for search columns:

```sql
search_vector tsvector generated always as (
  setweight(to_tsvector('simple'::regconfig, coalesce(name, '')), 'A') ||
  setweight(to_tsvector('simple'::regconfig, coalesce(subtitle, '')), 'B') ||
  setweight(to_tsvector('simple'::regconfig, coalesce(description, '')), 'C')
) stored,
```

Rule: the expression must be **immutable** (same input, same output, forever). `array_to_string` is only
STABLE, so Dalil wraps it in an immutable helper `private.array_text()` to use it in `posts.search_vector`.

## 4. Indexes: composite, partial, GIN, trigram

An index is a sorted copy of some columns that lets Postgres find rows without reading the whole table.

**Composite index matching a query's order.** The posts feed is "newest first, ties broken by id":

```sql
create index posts_created_at_id_idx on public.posts (created_at desc, id desc);
create index posts_author_feed_idx   on public.posts (author_id, created_at desc, id desc);
```

The second one serves "this author's posts, newest first": equality column first, then the sort columns.
It also covers the foreign key `author_id` (Postgres does not index foreign keys automatically; without
one, deleting a profile would scan all posts).

**Partial index.** Only indexes rows matching a `where`, so it is smaller and faster:

```sql
create index products_active_newest_idx on public.products (created_at desc, id desc) where is_active;
create index orders_pending_idx on public.orders (created_at, id) where status = 'pendingPayment';
```

Browse only ever shows active products, and the expiry job only looks for unpaid orders.

**GIN index for full-text search.** A tsvector holds many words per row; GIN ("generalized inverted
index") maps each word to the rows containing it:

```sql
create index places_search_vector_idx on public.places using gin (search_vector);
```

**Trigram index for "contains" search.** `pg_trgm` splits text into 3-letter pieces, so
`like '%بتراء%'` can use an index:

```sql
create index places_search_text_trgm_idx on public.places using gin (search_text extensions.gin_trgm_ops);
```

Why both: Postgres has no Arabic stemmer, so the `simple` full-text config matches word prefixes
(`pet` → `Petra`) but misses Arabic words with the attached article (`البتراء` when searching `بتراء`).
The trigram infix match catches those. The RPCs use `search_vector @@ tsq or search_text like '%' || phrase || '%'`.

## 5. Triggers

A trigger runs a function automatically before or after a row changes.

```sql
create or replace function private.set_updated_at()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function private.set_updated_at();
```

- `before` triggers can change `new` (the row about to be written) or reject it by raising.
- `after` triggers see the final row and are used for side effects on other tables.
- `update of col1, col2` limits a trigger to changes of those columns. Dalil uses it so a new like does
  not bump `posts.updated_at`:

```sql
create trigger posts_set_updated_at
  before update of title, text, hashtags, category, place_id, location, image_paths on public.posts
  for each row execute function private.set_updated_at();
```

A counter kept correct by a trigger (never read-modify-write from the app):

```sql
if tg_op = 'INSERT' then
  update public.posts set likes_count = likes_count + 1 where id = new.post_id;
else
  update public.posts set likes_count = greatest(likes_count - 1, 0) where id = old.post_id;
end if;
```

`likes_count = likes_count + 1` is atomic in one statement: two simultaneous likes both count.

## 6. Validation triggers and custom error codes

```sql
if new.seller_id is not null and new.kind = 'digital' then
  perform private.raise_api('validation_failed', 'Digital items are sold only by Dalil via In-App Purchase.');
end if;
```

`raise_api` raises with SQLSTATE `PT422`. PostgREST turns a `PTnnn` SQLSTATE into HTTP status nnn, and
the `hint` carries the API error code, so the app gets a 422 with a readable message instead of a raw
check violation.

```sql
raise exception using errcode = v_state, message = p_reason,
  hint = case when v_state = 'PT500' then 'internal' else p_code end;
```

## 7. RLS policies

Row Level Security filters rows per request. Turn it on, then add one policy per action:

```sql
alter table public.posts enable row level security;

create policy posts_update_own on public.posts for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));
```

- `to authenticated`: the policy applies only to signed-in requests. With RLS on and no policy for a
  role, that role sees nothing.
- `using`: which existing rows the statement may see / target. A row that fails it is silently skipped
  (an update of someone else's post updates 0 rows, no error).
- `with check`: what the row must look like after the insert / update. Failing it raises `42501`.
- `(select auth.uid())` instead of `auth.uid()`: wrapped in a sub-select, Postgres evaluates it once per
  query rather than once per row.

RLS decides **rows**; grants decide **columns**. They work together:

```sql
revoke all on public.posts from anon, authenticated;
grant select on public.posts to anon, authenticated;
grant update (title, text, hashtags, category, location) on public.posts to authenticated;
```

Now an author can edit their text but not `likes_count` or `author_id`, whatever the policy says.

A policy can call a helper to check the app role:

```sql
create policy places_insert_admin on public.places for insert to authenticated
  with check ((select private.is_admin()));
```

## 8. security definer and search_path

A function normally runs with the caller's rights (`security invoker`). `security definer` runs it with
its **owner's** rights, like `sudo` for one function. Dalil uses it when the caller must not have the
underlying right directly:

```sql
create or replace function private.award_xp(p_user_id uuid, p_amount integer)
returns integer
language sql
security definer
set search_path = ''
as $$
  update public.profiles
     set current_xp = greatest(0, current_xp + p_amount)
   where id = p_user_id
  returning current_xp
$$;
revoke execute on function private.award_xp(uuid, integer) from public, anon, authenticated;
grant execute on function private.award_xp(uuid, integer) to service_role;
```

Three rules come with every definer function:

1. `set search_path = ''`. Otherwise a caller could create `public.btrim` or a table with the same name
   in a schema earlier on the path and have your privileged function call it. With an empty path every
   name must be schema-qualified (`public.profiles`, `pg_catalog.btrim`), so nothing can be swapped in.
2. Revoke `execute` from `public` (Postgres grants it to everyone by default), then grant only to who
   needs it.
3. Do your own checks inside (`if (select auth.uid()) is null then raise ...`), because RLS no longer
   protects you: the owner owns the tables, so RLS does not apply to it.

## 9. Atomic stock decrement: update ... where stock >= qty

The race: two buyers want the last unit. "Read stock, check in Swift, write stock - 1" lets both succeed.
Dalil does the check and the write in one statement:

```sql
update public.products set stock = stock - v_line.quantity
where id = v_line.product_id and stock >= v_line.quantity;
if not found then
  perform private.raise_api('validation_failed', 'An item in your cart just sold out.');
end if;
```

If stock is too low the `where` matches no row, nothing changes, and `found` is false. Postgres row
locking makes the second buyer wait for the first and then re-check the `where` against the new value.
Checkout also locks the products first in a fixed order (`order by p.id ... for update of p`) so two
checkouts of the same items can never deadlock, and validates with a friendly message; the guarded
update is the safety net. Add `returning stock` when you need the new value back.

## 10. on conflict for idempotency

"Idempotent" means doing it twice has the same effect as doing it once. Phones retry; webhooks are
redelivered. A unique constraint plus `on conflict` makes that safe:

```sql
-- like a post: a second like is a no-op
insert into public.post_likes (post_id)
select p.id from public.posts p where p.id = p_post_id
on conflict do nothing;

-- payment webhook: each provider event applied exactly once
insert into private.payment_events (provider, event_id, type, order_id, payload)
values (...)
on conflict (provider, event_id) do nothing
returning id into v_inserted;          -- null when it was a duplicate
```

`on conflict ... do update` is an upsert. With a `where` it becomes conditional, used for StoreKit
renewals so an older transaction never overwrites newer state:

```sql
on conflict (original_transaction_id) do update set
  transaction_id = excluded.transaction_id, expires_at = excluded.expires_at, ...
where e.user_id = excluded.user_id
  and excluded.latest_purchase_at >= e.latest_purchase_at
```

`excluded` is the row you tried to insert. Checkout uses the same idea at the order level:
`unique (buyer_id, idempotency_key)`; a retry with the same key returns the existing order.

## 11. Keyset pagination

`offset 1000` makes Postgres read and throw away 1000 rows, and rows shift when new posts arrive.
Keyset pagination remembers the last row's sort values and asks for rows "after" it:

```sql
where (p_cursor_id is null or (f.created_at, f.id) < (p_cursor_created_at, p_cursor_id))
order by f.created_at desc, f.id desc
limit lim;
```

`(a, b) < (x, y)` is a row comparison: `a < x`, or `a = x and b < y`. The `id` breaks ties between rows
created in the same microsecond. With the matching index `(created_at desc, id desc)` every page costs
the same. Trending adds the score as the first key and freezes the 7-day window in the cursor:

```sql
where p_cursor_id is null
   or (s.score, s.created_at, s.id) < (p_cursor_score, p_cursor_created_at, p_cursor_id)
order by s.score desc, s.created_at desc, s.id desc
```

With plain PostgREST the same filter is written as
`?or=(created_at.lt.<ts>,and(created_at.eq.<ts>,id.lt.<id>))&order=created_at.desc,id.desc&limit=20`.

## 12. Views with security_invoker

A view is a saved query. By default a Postgres view runs with the **view owner's** rights, which would
bypass RLS on the tables behind it. `security_invoker = true` makes it run as the caller:

```sql
create or replace view public.posts_feed
with (security_invoker = true)
as
select p.id, p.author_id, a.display_name as author_display_name, ...,
       exists (select 1 from public.post_likes l
               where l.post_id = p.id and l.user_id = (select auth.uid())) as liked_by_me,
       p.created_at, p.updated_at
from public.posts p
join public.profiles a on a.id = p.author_id
left join public.places pl on pl.id = p.place_id;
```

The feed joins the author and place for the app, and RLS still decides what each caller sees:
`liked_by_me` is true only for your own likes because `post_likes` only shows you your rows.

## 13. Locks: for update, for share, skip locked

```sql
select * into v_order from public.orders o where o.id = p_order_id for update;
```

`for update` locks the row until the transaction ends; anyone else who wants to change or lock it waits.
`for share` allows other readers and other `for share` lockers but blocks updates and deletion. Checkout
used it on the buyer's profile until `20261120003000` switched to `for update`: a foreign-key check
(inserting a `cart_items` row) takes `for key share` on the referenced profile, which `for share` does not
block but `for update` does, so a cart line added mid-checkout now waits instead of slipping into the order.
`for update skip locked` (the expiry job) takes only rows nobody else holds, so parallel workers share
the queue instead of waiting.

## 14. Transactions in migrations

Every migration is wrapped in `begin; ... commit;`. If any statement fails, nothing from that file is
applied, so the database is never left half-migrated. The exceptions are the `pg_cron` blocks:
`20261120001100` runs one after `commit` with an exception handler (it can fail silently, see
[REVIEW.md](REVIEW.md)); `20261120003030` is a single `do` block that schedules the job on Supabase and
fails loudly there, and only raises a notice on plain Postgres.
