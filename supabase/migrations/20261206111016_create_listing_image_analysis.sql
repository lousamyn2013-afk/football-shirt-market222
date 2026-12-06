/*
# AI-fotoanalyse-tabel voor shirtadvertenties

1. Doel
   De backend analyseert shirtfoto's met AI (Groq Vision) en slaat de
   resultaten op zodat visueel zoeken mogelijk is.

2. Nieuwe tabel
   - listing_image_analysis: één rij per advertentie met de AI-beschrijving,
     kleuren, merken, soort shirt en details, plus wanneer het geanalyseerd is.
     De kolom listing_id is uniek (de backend gebruikt upsert op deze kolom).

3. Gewijzigde tabellen
   - geen

4. Beveiliging
   - RLS aan, zonder policies: geen enkele rol komt via de Data API bij deze
     tabel. Alleen de backend met de service_role-sleutel leest/schrijft.
   - Grant alleen aan service_role.
*/

create table if not exists public.listing_image_analysis (
  listing_id uuid primary key references public.listings(id) on delete cascade,
  image_url text not null default '',
  description text not null default '',
  colors jsonb not null default '[]'::jsonb,
  brands jsonb not null default '[]'::jsonb,
  shirt_type text not null default 'onbekend',
  details jsonb not null default '[]'::jsonb,
  analyzed_at timestamptz not null default now()
);

alter table public.listing_image_analysis enable row level security;

grant select, insert, update, delete on public.listing_image_analysis to service_role;
