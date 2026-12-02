-- Arabic versions of the user-facing place and AR experience fields. All nullable: the app shows
-- the Arabic value when its language is Arabic and falls back to the English column when null.
--
-- Search: the generated search columns now also cover the Arabic name, subtitle and description,
-- so search_places (prefix full-text on search_vector, trigram infix on search_text) matches
-- Arabic queries. The `simple` text-search config does no stemming, which is what Arabic needs
-- here (no Arabic dictionary ships with Postgres). ALTER COLUMN ... SET EXPRESSION (Postgres 17+)
-- rewrites the table once and rebuilds the GIN indexes on both columns.

begin;

alter table public.places
  add column if not exists name_ar         text constraint places_name_ar_check check (char_length(name_ar) between 1 and 200),
  add column if not exists subtitle_ar     text,
  add column if not exists description_ar  text,
  add column if not exists address_ar      text,
  add column if not exists city_ar         text,
  add column if not exists key_facts_ar    text[];

comment on column public.places.name_ar is 'Arabic name; null = show `name`. Same for the other *_ar columns.';
comment on column public.places.key_facts_ar is 'Arabic key facts; null = show `key_facts` (not merged item by item).';

-- Arabic diacritics (harakat, shadda, sukun, superscript alef) and tatweel are removed from the
-- Arabic text before indexing, so "الخرانة" finds "الخرّانة". translate() is immutable, as
-- generated columns require.
alter table public.places
  alter column search_vector set expression as (
    setweight(to_tsvector('simple'::regconfig, coalesce(name, '') || ' ' ||
      translate(coalesce(name_ar, ''), U&'\064B\064C\064D\064E\064F\0650\0651\0652\0670\0640', '')), 'A') ||
    setweight(to_tsvector('simple'::regconfig, coalesce(subtitle, '') || ' ' ||
      translate(coalesce(subtitle_ar, ''), U&'\064B\064C\064D\064E\064F\0650\0651\0652\0670\0640', '')), 'B') ||
    setweight(to_tsvector('simple'::regconfig, coalesce(description, '') || ' ' ||
      translate(coalesce(description_ar, ''), U&'\064B\064C\064D\064E\064F\0650\0651\0652\0670\0640', '')), 'C')
  ),
  alter column search_text set expression as (
    lower(coalesce(name, '') || ' ' || coalesce(subtitle, '') || ' ' || coalesce(description, '') || ' ' ||
          translate(coalesce(name_ar, '') || ' ' || coalesce(subtitle_ar, '') || ' ' || coalesce(description_ar, ''),
                    U&'\064B\064C\064D\064E\064F\0650\0651\0652\0670\0640', ''))
  );

alter table public.ar_experiences
  add column if not exists title_ar     text,
  add column if not exists subtitle_ar  text;

comment on column public.ar_experiences.title_ar is 'Arabic title; null = show `title`.';

commit;
