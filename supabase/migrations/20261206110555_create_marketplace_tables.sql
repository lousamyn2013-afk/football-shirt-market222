/*
# Football-Shirt-Market: volledige databasestructuur

1. Doel
   De app (index.html + server.js) verwacht acht tabellen. Deze migratie maakt
   alle tabellen, beveiliging (RLS) en toegangsrechten in één keer aan.

2. Nieuwe tabellen
   - profiles:    publiek profiel per account (id = account-id, gebruikersnaam,
                  bio, locatie, badges, laatst gezien)
   - listings:    advertenties (shirts) met titel, prijs, merk, maat, status,
                  foto-URL's
   - favorites:   favorieten per account (uniek per gebruiker + advertentie)
   - offers:      biedingen tussen koper en verkoper
   - messages:    berichten tussen gebruikers (optioneel gekoppeld aan een ad)
   - notifications: meldingen voor een gebruiker
   - reviews:     beoordelingen (sterren 1-5) van een gebruiker voor een ander
   - orders:      bestellingen met status (pending/paid/shipped/...)

3. Gewijzigde tabellen
   - geen (lege database)

4. Beveiliging (RLS + grants)
   - RLS aan op elke tabel, vier aparte policies per tabel (select/insert/
     update/delete), nooit FOR ALL.
   - Publieke leesrechten waar de app dat nodig heeft (listings, profielen,
     reviews) via de anon-sleutel; persoonlijke gegevens (favorieten,
     biedingen, berichten, meldingen, bestellingen) zijn strikt privé.
   - Profielrij wordt automatisch aangemaakt bij registratie (trigger) met de
     gebruikersnaam uit de registratie-metadata.
   - service_role krijgt volledige toegang (voor de backend-server).
   - Grants voor anon/authenticated/service_role op alle tabellen.

5. Belangrijk
   - Id's zijn uuid (wat de app verwacht).
   - listings.user_id bestaat en default naar auth.uid(): de frontend verwijdert
     advertenties via ?user_id=eq.<account-id>, dus die filter moet kloppen.
   - profiles.user_id is een gegenereerde kopie van profiles.id (de server leest
     user_id uit; hij is altijd gelijk aan het account-id).
   - Username heeft een unieke index zodat profiel-updates niet dubbel bestaan.
*/

create extension if not exists pgcrypto;

-- ============ PROFILES ============
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  user_id uuid generated always as (id) stored,
  username text not null,
  avatar_url text,
  bio text not null default '',
  location text not null default '',
  verified boolean not null default false,
  badges jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz
);

create unique index if not exists profiles_username_key
on public.profiles (lower(username));

alter table public.profiles enable row level security;

drop policy if exists "profiles_select_public" on public.profiles;
create policy "profiles_select_public"
on public.profiles for select
to anon, authenticated
using (true);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
on public.profiles for insert
to authenticated
with check (auth.uid() = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
on public.profiles for update
to authenticated
using (auth.uid() = id)
with check (auth.uid() = id);

drop policy if exists "profiles_delete_own" on public.profiles;
create policy "profiles_delete_own"
on public.profiles for delete
to authenticated
using (auth.uid() = id);

-- Profiel automatisch aanmaken bij elke nieuwe accountregistratie,
-- met de gekozen gebruikersnaam uit de registratie-metadata.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, username, location)
  values (
    new.id,
    coalesce(
      nullif(new.raw_user_meta_data ->> 'username', ''),
      split_part(new.email, '@', 1)
    ),
    coalesce(new.raw_user_meta_data ->> 'location', '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- ============ LISTINGS ============
create table if not exists public.listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  user_id uuid generated always as (seller_id) stored,
  title text not null,
  description text not null default '',
  price numeric(10,2) not null check (price >= 0),
  brand text not null default '',
  size text not null default '',
  condition text not null default '',
  category text not null default 'Club',
  image_urls jsonb not null default '[]'::jsonb,
  status text not null default 'active',
  created_at timestamptz not null default now()
);

create index if not exists listings_seller_idx on public.listings (seller_id);
create index if not exists listings_status_idx on public.listings (status);
create index if not exists listings_created_idx on public.listings (created_at desc);

alter table public.listings enable row level security;

drop policy if exists "listings_select_public" on public.listings;
create policy "listings_select_public"
on public.listings for select
to anon, authenticated
using (true);

drop policy if exists "listings_insert_own" on public.listings;
create policy "listings_insert_own"
on public.listings for insert
to authenticated
with check (auth.uid() = seller_id);

drop policy if exists "listings_update_own" on public.listings;
create policy "listings_update_own"
on public.listings for update
to authenticated
using (auth.uid() = seller_id)
with check (auth.uid() = seller_id);

drop policy if exists "listings_delete_own" on public.listings;
create policy "listings_delete_own"
on public.listings for delete
to authenticated
using (auth.uid() = seller_id);

-- ============ FAVORITES ============
create table if not exists public.favorites (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  listing_id uuid not null references public.listings(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, listing_id)
);

alter table public.favorites enable row level security;

drop policy if exists "favorites_select_own" on public.favorites;
create policy "favorites_select_own"
on public.favorites for select
to authenticated
using (auth.uid() = user_id);

drop policy if exists "favorites_insert_own" on public.favorites;
create policy "favorites_insert_own"
on public.favorites for insert
to authenticated
with check (auth.uid() = user_id);

drop policy if exists "favorites_delete_own" on public.favorites;
create policy "favorites_delete_own"
on public.favorites for delete
to authenticated
using (auth.uid() = user_id);

-- ============ OFFERS ============
create table if not exists public.offers (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  amount numeric(10,2) not null check (amount > 0),
  status text not null default 'pending',
  created_at timestamptz not null default now()
);

create index if not exists offers_buyer_idx on public.offers (buyer_id);
create index if not exists offers_seller_idx on public.offers (seller_id);

alter table public.offers enable row level security;

drop policy if exists "offers_select_participants" on public.offers;
create policy "offers_select_participants"
on public.offers for select
to authenticated
using (auth.uid() = buyer_id or auth.uid() = seller_id);

drop policy if exists "offers_insert_buyer" on public.offers;
create policy "offers_insert_buyer"
on public.offers for insert
to authenticated
with check (auth.uid() = buyer_id);

drop policy if exists "offers_update_seller" on public.offers;
create policy "offers_update_seller"
on public.offers for update
to authenticated
using (auth.uid() = seller_id)
with check (auth.uid() = seller_id);

drop policy if exists "offers_delete_participants" on public.offers;
create policy "offers_delete_participants"
on public.offers for delete
to authenticated
using (auth.uid() = buyer_id or auth.uid() = seller_id);

-- ============ MESSAGES ============
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  listing_id uuid references public.listings(id) on delete set null,
  text text not null default '',
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists messages_sender_idx on public.messages (sender_id);
create index if not exists messages_receiver_idx on public.messages (receiver_id);

alter table public.messages enable row level security;

drop policy if exists "messages_select_participants" on public.messages;
create policy "messages_select_participants"
on public.messages for select
to authenticated
using (auth.uid() = sender_id or auth.uid() = receiver_id);

drop policy if exists "messages_insert_sender" on public.messages;
create policy "messages_insert_sender"
on public.messages for insert
to authenticated
with check (auth.uid() = sender_id);

drop policy if exists "messages_update_receiver" on public.messages;
create policy "messages_update_receiver"
on public.messages for update
to authenticated
using (auth.uid() = receiver_id)
with check (auth.uid() = receiver_id);

drop policy if exists "messages_delete_participants" on public.messages;
create policy "messages_delete_participants"
on public.messages for delete
to authenticated
using (auth.uid() = sender_id or auth.uid() = receiver_id);

-- ============ NOTIFICATIONS ============
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null default 'system',
  title text not null default 'Melding',
  message text not null default '',
  listing_id uuid references public.listings(id) on delete set null,
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_idx on public.notifications (user_id);

alter table public.notifications enable row level security;

drop policy if exists "notifications_select_own" on public.notifications;
create policy "notifications_select_own"
on public.notifications for select
to authenticated
using (auth.uid() = user_id);

drop policy if exists "notifications_insert_own" on public.notifications;
create policy "notifications_insert_own"
on public.notifications for insert
to authenticated
with check (auth.uid() = user_id);

drop policy if exists "notifications_update_own" on public.notifications;
create policy "notifications_update_own"
on public.notifications for update
to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop policy if exists "notifications_delete_own" on public.notifications;
create policy "notifications_delete_own"
on public.notifications for delete
to authenticated
using (auth.uid() = user_id);

-- ============ REVIEWS ============
create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid,
  from_user_id uuid not null references public.profiles(id) on delete cascade,
  to_user_id uuid not null references public.profiles(id) on delete cascade,
  rating integer not null check (rating >= 1 and rating <= 5),
  text text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists reviews_to_user_idx on public.reviews (to_user_id);

alter table public.reviews enable row level security;

drop policy if exists "reviews_select_public" on public.reviews;
create policy "reviews_select_public"
on public.reviews for select
to anon, authenticated
using (true);

drop policy if exists "reviews_insert_own" on public.reviews;
create policy "reviews_insert_own"
on public.reviews for insert
to authenticated
with check (auth.uid() = from_user_id);

drop policy if exists "reviews_delete_own" on public.reviews;
create policy "reviews_delete_own"
on public.reviews for delete
to authenticated
using (auth.uid() = from_user_id);

-- ============ ORDERS ============
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.listings(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  price numeric(10,2) not null check (price >= 0),
  status text not null default 'pending',
  tracking_number text,
  created_at timestamptz not null default now()
);

create index if not exists orders_buyer_idx on public.orders (buyer_id);
create index if not exists orders_seller_idx on public.orders (seller_id);

alter table public.orders enable row level security;

drop policy if exists "orders_select_participants" on public.orders;
create policy "orders_select_participants"
on public.orders for select
to authenticated
using (auth.uid() = buyer_id or auth.uid() = seller_id);

drop policy if exists "orders_insert_buyer" on public.orders;
create policy "orders_insert_buyer"
on public.orders for insert
to authenticated
with check (auth.uid() = buyer_id);

drop policy if exists "orders_update_participants" on public.orders;
create policy "orders_update_participants"
on public.orders for update
to authenticated
using (auth.uid() = buyer_id or auth.uid() = seller_id)
with check (auth.uid() = buyer_id or auth.uid() = seller_id);

drop policy if exists "orders_delete_participants" on public.orders;
create policy "orders_delete_participants"
on public.orders for delete
to authenticated
using (auth.uid() = buyer_id or auth.uid() = seller_id);

-- ============ GRANTS ============
grant usage on schema public to anon, authenticated, service_role;

grant select on public.profiles to anon, authenticated;
grant insert, update, delete on public.profiles to authenticated;
grant select on public.listings to anon, authenticated;
grant insert, update, delete on public.listings to authenticated;
grant select, insert, delete on public.favorites to authenticated;
grant select, insert, update, delete on public.offers to authenticated;
grant select, insert, update, delete on public.messages to authenticated;
grant select, insert, update, delete on public.notifications to authenticated;
grant select on public.reviews to anon, authenticated;
grant insert, delete on public.reviews to authenticated;
grant select, insert, update, delete on public.orders to authenticated;

grant all on public.profiles to service_role;
grant all on public.listings to service_role;
grant all on public.favorites to service_role;
grant all on public.offers to service_role;
grant all on public.messages to service_role;
grant all on public.notifications to service_role;
grant all on public.reviews to service_role;
grant all on public.orders to service_role;

revoke execute on function public.handle_new_user() from public, anon;
grant execute on function public.handle_new_user() to service_role;
