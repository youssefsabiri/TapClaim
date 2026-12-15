-- TapClaim database (Supabase / Postgres)
-- Run once in the Supabase dashboard: SQL Editor → New query → paste → Run.

-- 1. Profiles: one row per user. Only the user can read or change their own row,
--    so nobody can find out who owns which food.
create table if not exists public.profiles (
  id                 uuid primary key references auth.users (id) on delete cascade,
  full_name          text,
  phone              text unique,
  remind_days_before integer not null default 1 check (remind_days_before between 0 and 60),
  remind_minutes     integer not null default 540 check (remind_minutes between 0 and 1439), -- 540 = 09:00
  reminders_set      boolean not null default false,
  created_at         timestamptz not null default now()
);

alter table public.profiles enable row level security;

drop policy if exists "read own profile"   on public.profiles;
drop policy if exists "insert own profile" on public.profiles;
drop policy if exists "update own profile" on public.profiles;
create policy "read own profile"   on public.profiles for select to authenticated using (id = auth.uid());
create policy "insert own profile" on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "update own profile" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Create the profile automatically when someone signs up (name + phone come from the app).
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, phone)
  values (new.id, new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'phone')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 2. Claims: one row per claimed tag (one fridge in this demo, so the tag number is the key).
--    Everyone logged in can see food name + expiry (to grey out taken tags),
--    only the owner can add or remove their own claim. Names live in profiles, which stay private.
create table if not exists public.claims (
  tag_minor   integer primary key check (tag_minor between 1 and 65535),
  owner_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  food_name   text not null check (char_length(food_name) between 1 and 60),
  expiry_date date not null,
  claimed_at  timestamptz not null default now()
);

alter table public.claims enable row level security;

drop policy if exists "everyone reads claims" on public.claims;
drop policy if exists "claim for yourself"    on public.claims;
drop policy if exists "edit own claims"       on public.claims;
drop policy if exists "untag own claims"      on public.claims;
create policy "everyone reads claims" on public.claims for select to authenticated using (true);
create policy "claim for yourself"    on public.claims for insert to authenticated with check (owner_id = auth.uid());
create policy "edit own claims"       on public.claims for update to authenticated using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy "untag own claims"      on public.claims for delete to authenticated using (owner_id = auth.uid());

-- 3. Pickup alerts: "someone picked up your food". Written by the phone/watch that held the item,
--    readable only by the item's owner. No names are shown in either direction.
create table if not exists public.claim_alerts (
  id          bigint generated always as identity primary key,
  tag_minor   integer not null,
  owner_id    uuid not null references public.profiles (id) on delete cascade,
  food_name   text not null,
  reporter_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  created_at  timestamptz not null default now(),
  seen        boolean not null default false
);
create index if not exists claim_alerts_owner_idx on public.claim_alerts (owner_id, seen);
create index if not exists claim_alerts_reporter_idx on public.claim_alerts (reporter_id);
alter table public.claim_alerts enable row level security;
create policy "report a pickup of someone else's item" on public.claim_alerts for insert to authenticated
  with check (reporter_id = (select auth.uid()) and owner_id <> (select auth.uid())
              and exists (select 1 from public.claims c where c.tag_minor = claim_alerts.tag_minor and c.owner_id = claim_alerts.owner_id));
create policy "owners read their alerts" on public.claim_alerts for select to authenticated using (owner_id = (select auth.uid()));
create policy "owners mark alerts seen" on public.claim_alerts for update to authenticated
  using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
