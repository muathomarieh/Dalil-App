# Queries: every query the app runs, and admin queries

Two parts:

1. **What the app sends.** Each Swift call in `Dalil/Data/Repositories/Supabase/` next to the SQL that
   PostgREST runs for it. Every query runs **as the signed-in user** (role `authenticated`,
   `auth.uid()` = their id), so RLS applies on top of the `where` you see. `:uid` means the caller's id.
2. **Admin and maintenance queries** for the Supabase SQL editor (they run as the owner, RLS is
   bypassed, so be careful with writes).

Column lists are the exact `columns` constants of the DTOs in `Dalil/Data/DTOs/`. How the tables,
policies and functions work: [TABLES.md](TABLES.md), [AUTH_AND_RLS.md](AUTH_AND_RLS.md),
[FUNCTIONS.md](FUNCTIONS.md). Why each SQL pattern is used: [SQL_GUIDE.md](SQL_GUIDE.md).

---

## Part 1: what the app sends

### Profile and settings (`SupabaseUserRepository`)

```sql
-- me(): two queries in parallel
select id, user_type, display_name, bio, avatar_path, current_xp, level, next_level_xp,
       current_title, stamps_collected, places_visited, created_at, updated_at
from public.profiles
where id = :uid;

select notifications_enabled, email_notifications, push_notifications, location_sharing,
       language, is_dark_theme
from public.user_settings
where user_id = :uid;

-- updateMe(): only these columns are writable by the user (column grants)
update public.profiles
set display_name = :display_name, bio = :bio, avatar_path = :avatar_path
where id = :uid;

update public.user_settings
set notifications_enabled = :n, email_notifications = :e, push_notifications = :p,
    location_sharing = :l, language = :lang, is_dark_theme = :dark
where user_id = :uid;

-- summary(id): another user's public card
select id, display_name, avatar_path, level
from public.profiles
where id = :id;
```

`deleteMe()` calls the Edge Function `delete-account`, not SQL from the app.

### Auth (`SupabaseAuthRepository`)

Sign-up, sign-in (email, Apple, Google) and sign-out go to Supabase Auth, not to your tables. The
`on_auth_user_created` trigger then creates the `profiles` and `user_settings` rows. One RPC:

```sql
-- First social sign-in that picked "Business"
select public.set_user_type('Business');
```

### Places and AR (`SupabasePlaceRepository`, `SupabaseARExperienceRepository`)

```sql
-- list(category, query, cursor): search + keyset pagination
select id, name, name_ar, subtitle, subtitle_ar, description, description_ar, latitude, longitude,
       address, address_ar, city, city_ar, category, images, rating, review_count, key_facts,
       key_facts_ar, opening_hours, pricing, accessibility, narration_url_en, narration_url_ar,
       created_at, updated_at
from public.search_places(
  p_q => 'pet',   -- Arabic works too: 'البتر' (prefix), 'الملوك الستة' (infix); diacritics are ignored p_category => null, p_limit => 20,
  p_cursor_created_at => null, p_cursor_id => null
);

-- trending(limit)
select <same columns> from public.places
order by popularity desc, id desc
limit 10;

-- get(id)  (also used by the community card's "Visit This")
select <same columns> from public.places where id = :place_id;

-- AR experience of a place (none → the app shows "not available")
select id, place_id, title, title_ar, subtitle, subtitle_ar, model_kind, model_reference, initial_size
from public.ar_experiences
where place_id = :place_id;
```

### Community (`SupabasePostRepository`)

```sql
-- list(filter, cursor): the feed. p_sort 'newest' or 'trending' (likes in the last 7 days)
select *
from public.list_posts(
  p_category => 'historical', p_place_id => null, p_author_id => null,
  p_q => null, p_sort => 'newest', p_limit => 20,
  p_cursor_created_at => null, p_cursor_id => null,
  p_cursor_score => null, p_window_end => null
);

-- get(id): one post with author, level, place name and liked_by_me
select * from public.posts_feed where id = :post_id;

-- create(draft): author_id comes from its default, auth.uid()
insert into public.posts (title, text, hashtags, category, place_id, location, image_paths)
values ('Al-Khazneh at dawn', 'Walked the Siq before sunrise…', array['petra','sunrise'],
        'historical', :place_id, 'Petra', array[':uid/3f2c….jpg'])
returning id;

-- update(id, fields)
update public.posts
set title = :title, text = :text, hashtags = :tags, category = :category, location = :location
where id = :post_id
returning id;

-- delete(id)  (author, or an admin)
delete from public.posts where id = :post_id;

-- setLiked(true/false): returns the new count and state
select * from public.like_post(:post_id);
select * from public.unlike_post(:post_id);
```

The community card reads these `posts_feed` / `list_posts` columns: `title`, `hashtags`,
`image_paths`, `likes_count`, `liked_by_me` (front); `author_display_name`, `author_avatar_path`,
`author_level`, `text`, `created_at`, `location`, `place_name`, `place_id` (back).

### Achievements (`SupabaseAchievementRepository`)

```sql
-- all achievements
select id, title, description, image_url, rarity, xp_reward
from public.achievements
order by xp_reward, title;

-- mine
select ua.earned_at, ua.achievement_id,
       a.id, a.title, a.description, a.image_url, a.rarity, a.xp_reward
from public.user_achievements ua
join public.achievements a on a.id = ua.achievement_id
where ua.user_id = :uid
order by ua.earned_at desc, ua.achievement_id desc;
```

### Bug reports (`SupabaseBugReportRepository`)

```sql
-- Settings → Report a Bug. user_id and status come from their defaults; the trigger trims the text
-- and refuses an 11th report within 24 hours (PT429 rate_limited → the app shows the message).
insert into public.bug_reports (category, title, description, app_version, os_version, device_model)
values ('crash', 'App closes', 'It closes when I open the AR tour.', '1.0 (1)', 'iOS 26.5', 'iPhone18,1');
```

### AI chat (`SupabaseAIChatRepository`)

No SQL from the app: `POST /functions/v1/ai-chat` with the user's token, read as Server-Sent Events
(`URLSession.bytes`). The function runs `ai_chat_start`, `match_knowledge_chunks` and `ai_chat_finish`
([FUNCTIONS.md](FUNCTIONS.md#ai-chat)).

### Uploads (`SupabaseUploadRepository`)

Photos go to Storage, not SQL: `avatars/<uid>/<uuid>.jpg`, `post-images/<uid>/<uuid>.jpg`,
`product-images/<uid>/<uuid>.jpg`. Storage policies only allow writes under the caller's own folder.

### Store (`SupabaseStoreRepository`)

```sql
select * from public.store_config();      -- payment provider and currencies

-- home(): five queries in parallel, 10 rows each
-- product columns: id, kind, category, title, description, price_minor, currency, image_urls,
-- stock, app_store_product_id, place_id, city, rating, review_count, is_active, popularity,
-- created_at, updated_at, is_owned, seller (id, store_name, logo_url, is_verified)
select p.*, s.id, s.store_name, s.logo_url, s.is_verified
from public.products p
left join public.seller_profiles s on s.id = p.seller_id
where p.is_active
order by p.popularity desc, p.id desc limit 10;                        -- featured
-- … where p.is_active and p.kind = 'digital'    order by price_minor, id
-- … where p.is_active and p.kind = 'experience' order by created_at desc, id desc
-- … where p.is_active and p.kind = 'physical'   order by created_at desc, id desc
select id, user_id, store_name, bio, logo_url, cover_url, city, rating, review_count,
       is_verified, product_count, created_at
from public.seller_profiles
order by popularity desc, id desc limit 10;                             -- sellers

-- products(query): filters + full-text prefix search + keyset
select <product columns>
from public.products p
where p.is_active
  and p.kind = 'physical'                                  -- optional
  and p.category = 'jewelry'                               -- optional
  and p.city ilike '%amman%'                               -- optional
  and p.search_vector @@ to_tsquery('simple', 'silver:*')  -- optional
order by p.created_at desc, p.id desc
limit 20;

select <product columns> from public.products where id = :product_id;
select <seller columns> from public.seller_profiles where id = :seller_id;
```

### Cart (`SupabaseCartRepository`)

```sql
select c.quantity, c.created_at, p.*, s.id, s.store_name, s.logo_url, s.is_verified
from public.cart_items c
join public.products p on p.id = c.product_id
left join public.seller_profiles s on s.id = p.seller_id
where c.user_id = :uid
order by c.created_at, c.product_id;

-- set quantity (user_id from its default)
insert into public.cart_items (product_id, quantity) values (:product_id, 2)
on conflict (user_id, product_id) do update set quantity = excluded.quantity;

-- quantity 0 / clear
delete from public.cart_items where user_id = :uid and product_id = :product_id;
delete from public.cart_items where user_id = :uid;
```

### Orders and purchases (`SupabaseOrderRepository`, `SupabaseEntitlementRepository`)

```sql
-- list(cursor)
select o.id, o.status, o.subtotal_minor, o.shipping_minor, o.total_minor, o.currency,
       o.shipping_address, public.refund_pending_minor(o) as refund_pending_minor,
       o.created_at, o.updated_at,
       i.product_id, i.title, i.image_url, i.unit_price_minor, i.quantity, i.seller_id
from public.orders o
join public.order_items i on i.order_id = o.id
where o.buyer_id = :uid
order by o.created_at desc, o.id desc, i.created_at, i.title, i.id;

select * from public.my_order(:order_id);

-- owned digital items (StoreKit purchases verified by the apple-entitlements function)
select product_id, app_store_product_id, original_transaction_id, purchased_at, expires_at
from public.active_entitlements
where user_id = :uid
order by purchased_at;
```

Checkout, payment confirmation and App Store verification go through the Edge Functions
`checkout`, `checkout/orders/<id>/confirm-payment` and `apple-entitlements`. Inside, `checkout` runs
`public.checkout(idempotency_key, shipping_address)`, one transaction that locks the cart, checks
stock and creates the order (see [STORE_FLOWS.md](STORE_FLOWS.md)).

### Seller hub (`SupabaseSellerRepository`)

```sql
select <seller columns> from public.seller_profiles where user_id = :uid;

-- create or edit my shop (user_id from its default)
insert into public.seller_profiles (store_name, bio, logo_url, cover_url, city)
values (:name, :bio, :logo, :cover, :city)
on conflict (user_id) do update
  set store_name = excluded.store_name, bio = excluded.bio, logo_url = excluded.logo_url,
      cover_url = excluded.cover_url, city = excluded.city
returning *;

-- my products
select <product columns>
from public.products p
join public.seller_profiles s on s.id = p.seller_id
where s.user_id = :uid
order by p.created_at desc, p.id desc;

insert into public.products (seller_id, kind, category, title, description, price_minor, …)
values (:my_seller_id, 'physical', …) returning id;
update public.products set title = :title, price_minor = :price, … where id = :id returning id;
update public.products set is_active = false where id = :id returning id;   -- "delete"

select * from public.seller_orders(p_status => 'paid', p_limit => 20, p_cursor => null);
select * from public.seller_update_order(:order_id, 'shipped', 'TRACK123');
select * from public.seller_stats();
```

---

## Part 2: admin and maintenance queries (SQL editor)

### Users

```sql
-- Everyone, newest first, with role and level
select u.email, u.created_at, u.email_confirmed_at is not null as confirmed,
       u.raw_app_meta_data->>'provider' as provider,
       p.display_name, p.role, p.user_type, p.current_xp, p.level
from auth.users u
join public.profiles p on p.id = u.id
order by u.created_at desc;

-- Make someone admin (or back to traveler / business)
update public.profiles set role = 'admin'
where id = (select id from auth.users where email = 'someone@example.com')
returning role;

-- Give XP by granting an achievement (credits XP once; level updates automatically)
select private.grant_achievement(
  (select id from auth.users where email = 'someone@example.com'),
  (select id from public.achievements where slug = 'petra')
);
```

### Content

```sql
-- Add a place. slug: lowercase-with-dashes; category: historical, cultural, natural, religious,
-- entertainment, food or shopping; opening_hours must have all seven days.
insert into public.places (slug, name, subtitle, description, latitude, longitude, address, city,
                           category, images, key_facts, opening_hours, pricing)
values ('jerash', 'Jerash', 'Pompeii of the East',
        'One of the best-preserved Roman provincial cities in the world.',
        32.2747, 35.8914, 'Jerash', 'Jerash', 'historical', array['jerash'],
        array['Hadrian''s Arch, 129 CE', 'Oval Plaza with 56 columns'],
        (select jsonb_object_agg(d, jsonb_build_object('isOpen', true, 'openTime', '08:00', 'closeTime', '18:00'))
         from unnest(array['monday','tuesday','wednesday','thursday','friday','saturday','sunday']) as d),
        10)
returning id;
-- Places have one language per row (no Arabic columns yet), so Arabic search only finds places
-- whose name, subtitle or description contain Arabic text.

-- Posts per place, most liked first
select pl.name, count(p.*) as posts, coalesce(sum(p.likes_count), 0) as likes
from public.places pl
left join public.posts p on p.place_id = pl.id
group by pl.name
order by likes desc;

-- Remove an abusive post
delete from public.posts where id = :post_id;
```

### Bug reports

```sql
-- Open reports, newest first, with who sent them
select r.created_at, r.category, r.title, r.description, r.app_version, r.os_version, r.device_model,
       p.display_name, u.email
from public.bug_reports r
join public.profiles p on p.id = r.user_id
join auth.users u on u.id = r.user_id
where r.status = 'open'
order by r.created_at desc;

-- Move a report along: in_progress, resolved or closed
update public.bug_reports set status = 'resolved' where id = :report_id returning status;

-- Reports per category this month
select category, count(*) from public.bug_reports
where created_at >= date_trunc('month', now())
group by category order by count(*) desc;
```

### Store

```sql
-- Orders by status today
select status, count(*), sum(total_minor) / 100.0 as total
from public.orders
where created_at >= current_date
group by status;

-- Low stock
select title, stock from public.products
where is_active and stock is not null and stock <= 3
order by stock;
```

### AI chat

```sql
-- Today's heaviest users (days are Asia/Amman).
select p.username, u.requests, u.input_tokens, u.output_tokens
from public.ai_usage u join public.profiles p on p.id = u.user_id
where u.day = (now() at time zone 'Asia/Amman')::date
order by u.requests desc limit 20;

-- Tokens per day (estimate cost with the model prices in docs/AI_PLAN.md).
select day, sum(requests) as requests, sum(input_tokens) as input_tokens, sum(output_tokens) as output_tokens
from public.ai_usage group by day order by day desc limit 30;

-- What the knowledge base holds.
select coalesce(pl.slug, '(general)') as place, k.lang, count(*) as chunks, sum(k.token_count) as tokens
from public.knowledge_chunks k left join public.places pl on pl.id = k.place_id
group by 1, 2 order by 1, 2;
```

### Health checks

```sql
-- Counts, buckets, migrations and the cron job in one go
select
  (select count(*) from auth.users)                          as users,
  (select count(*) from public.posts)                        as posts,
  (select count(*) from public.places)                       as places,
  (select json_agg(id) from storage.buckets)                 as buckets,
  (select count(*) from supabase_migrations.schema_migrations) as migrations,
  (select json_agg(json_build_object('job', jobname, 'active', active)) from cron.job) as cron;

-- Last runs of the pending-order expiry job
select status, return_message, start_time
from cron.job_run_details
order by start_time desc
limit 10;

-- Slowest queries (needs pg_stat_statements, on by default in Supabase)
select calls, round(mean_exec_time::numeric, 1) as avg_ms, left(query, 120) as query
from extensions.pg_stat_statements
order by mean_exec_time desc
limit 10;
```

### See what a user sees (RLS test)

```sql
begin;
-- Look the user up first: once the role is switched, auth.users is no longer readable.
select set_config('request.jwt.claims',
  json_build_object('sub', (select id from auth.users where email = 'someone@example.com'),
                    'role', 'authenticated')::text, true);
set local role authenticated;
select count(*) from public.cart_items;   -- only their rows
rollback;
```
