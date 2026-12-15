-- Mohammad Korim Portfolio - Supabase setup (run ONCE)
-- Supabase Dashboard > SQL Editor > paste all > Run.
-- Creates only NEW tables (prefix mk_). Existing tables are not touched.

-- 1) Admin list (only these emails can manage the site)
create table if not exists public.mk_admins (
  email text primary key,
  created_at timestamptz not null default now()
);
insert into public.mk_admins (email) values ('mdkorimdeveloper@gmail.com')
on conflict (email) do nothing;

create or replace function public.mk_is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.mk_admins
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;

-- 2) Tables
create table if not exists public.mk_site_data (
  id text primary key,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create table if not exists public.mk_orders (
  id uuid primary key default gen_random_uuid(),
  data jsonb not null,
  created_at timestamptz not null default now()
);
create table if not exists public.mk_messages (
  id uuid primary key default gen_random_uuid(),
  data jsonb not null,
  created_at timestamptz not null default now()
);

alter table public.mk_admins enable row level security;
alter table public.mk_site_data enable row level security;
alter table public.mk_orders enable row level security;
alter table public.mk_messages enable row level security;

-- 3) Policies
drop policy if exists "mk admin reads own row" on public.mk_admins;
create policy "mk admin reads own row" on public.mk_admins for select to authenticated
  using (lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));

drop policy if exists "mk public reads site data" on public.mk_site_data;
create policy "mk public reads site data" on public.mk_site_data for select to anon, authenticated using (true);
drop policy if exists "mk admin inserts site data" on public.mk_site_data;
create policy "mk admin inserts site data" on public.mk_site_data for insert to authenticated with check (public.mk_is_admin());
drop policy if exists "mk admin updates site data" on public.mk_site_data;
create policy "mk admin updates site data" on public.mk_site_data for update to authenticated
  using (public.mk_is_admin()) with check (public.mk_is_admin());

-- Visitors can only SEND orders/messages. Only admin can read, edit, delete.
drop policy if exists "mk visitors send orders" on public.mk_orders;
create policy "mk visitors send orders" on public.mk_orders for insert to anon, authenticated
  with check (jsonb_typeof(data) = 'object');
drop policy if exists "mk admin manages orders" on public.mk_orders;
create policy "mk admin manages orders" on public.mk_orders for all to authenticated
  using (public.mk_is_admin()) with check (public.mk_is_admin());

drop policy if exists "mk visitors send messages" on public.mk_messages;
create policy "mk visitors send messages" on public.mk_messages for insert to anon, authenticated
  with check (jsonb_typeof(data) = 'object');
drop policy if exists "mk admin manages messages" on public.mk_messages for all to authenticated
  using (public.mk_is_admin()) with check (public.mk_is_admin());

-- 4) Storage bucket for photos/videos (public read, admin upload, 50 MB max)
insert into storage.buckets (id, name, public, file_size_limit)
values ('mk-media', 'mk-media', true, 52428800)
on conflict (id) do nothing;

drop policy if exists "mk media public read" on storage.objects;
create policy "mk media public read" on storage.objects for select to anon, authenticated
  using (bucket_id = 'mk-media');
drop policy if exists "mk media admin insert" on storage.objects;
create policy "mk media admin insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'mk-media' and public.mk_is_admin());
drop policy if exists "mk media admin update" on storage.objects;
create policy "mk media admin update" on storage.objects for update to authenticated
  using (bucket_id = 'mk-media' and public.mk_is_admin());
drop policy if exists "mk media admin delete" on storage.objects;
create policy "mk media admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'mk-media');

-- 5) Then: Authentication > Users > Add user (mdkorimdeveloper@gmail.com + strong password, Auto Confirm ON)
--    and turn OFF public sign-ups (Authentication > Sign In / Providers > Email).
