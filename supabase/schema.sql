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

-- =====================================================================
-- v3: shared items, free-to-take, food log (waste & savings summary)
-- =====================================================================

alter table public.claims add column if not exists is_free boolean not null default false;
alter table public.claim_alerts add column if not exists kind text not null default 'pickup'
  check (kind in ('pickup', 'taken_free'));

create table if not exists public.claim_shares (
  tag_minor    integer not null references public.claims(tag_minor) on delete cascade,
  user_id      uuid    not null references public.profiles(id) on delete cascade,
  display_name text,
  created_at   timestamptz not null default now(),
  primary key (tag_minor, user_id)
);
alter table public.claim_shares enable row level security;

create table if not exists public.food_log (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  food_name   text not null,
  outcome     text not null check (outcome in ('eaten', 'wasted', 'shared')),
  expiry_date date,
  logged_at   timestamptz not null default now()
);
alter table public.food_log enable row level security;

-- Co-owners may untag too.
drop policy if exists "untag own claims" on public.claims;
drop policy if exists "untag own or shared claims" on public.claims;
create policy "untag own or shared claims" on public.claims for delete to authenticated
  using (owner_id = (select auth.uid())
         or exists (select 1 from public.claim_shares s
                    where s.tag_minor = claims.tag_minor and s.user_id = (select auth.uid())));

create policy "see own shares or shares of own claims" on public.claim_shares for select to authenticated
  using (user_id = (select auth.uid())
         or exists (select 1 from public.claims c
                    where c.tag_minor = claim_shares.tag_minor and c.owner_id = (select auth.uid())));
create policy "owner removes a share" on public.claim_shares for delete to authenticated
  using (exists (select 1 from public.claims c
                 where c.tag_minor = claim_shares.tag_minor and c.owner_id = (select auth.uid())));

create policy "read own food log"  on public.food_log for select to authenticated using (user_id = (select auth.uid()));
create policy "write own food log" on public.food_log for insert to authenticated with check (user_id = (select auth.uid()));

-- Share an item with another resident by phone number (owner only).
create or replace function public.share_claim(p_tag integer, p_phone text)
returns text language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_name text;
begin
  if not exists (select 1 from public.claims where tag_minor = p_tag and owner_id = auth.uid()) then
    raise exception 'Only the owner can share this item.';
  end if;
  select id, full_name into v_id, v_name from public.profiles where phone = p_phone;
  if v_id is null then raise exception 'No TapClaim account uses that phone number.'; end if;
  if v_id = auth.uid() then raise exception 'That is your own phone number.'; end if;
  insert into public.claim_shares (tag_minor, user_id, display_name) values (p_tag, v_id, v_name)
  on conflict (tag_minor, user_id) do nothing;
  return v_name;
end; $$;

-- Take an item offered free: logs "shared" for the owner, tells them, frees the tag.
create or replace function public.take_free_item(p_tag integer)
returns text language plpgsql security definer set search_path = '' as $$
declare v_claim public.claims%rowtype;
begin
  select * into v_claim from public.claims where tag_minor = p_tag and is_free for update;
  if not found then raise exception 'This item is no longer free to take.'; end if;
  if v_claim.owner_id = auth.uid() then raise exception 'This is your own item.'; end if;
  insert into public.food_log (user_id, food_name, outcome, expiry_date)
  values (v_claim.owner_id, v_claim.food_name, 'shared', v_claim.expiry_date);
  insert into public.claim_alerts (tag_minor, owner_id, food_name, reporter_id, kind)
  values (p_tag, v_claim.owner_id, v_claim.food_name, auth.uid(), 'taken_free');
  delete from public.claims where tag_minor = p_tag;
  return v_claim.food_name;
end; $$;

revoke execute on function public.share_claim(integer, text) from public, anon;
revoke execute on function public.take_free_item(integer) from public, anon;
grant execute on function public.share_claim(integer, text) to authenticated;
grant execute on function public.take_free_item(integer) to authenticated;
