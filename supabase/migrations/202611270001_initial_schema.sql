-- Everkeep initial schema. Run in Supabase SQL Editor or via Supabase CLI.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 display_name text not null default '',
 email text,
 role text not null default 'user' check (role in ('user','admin')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 insert into public.profiles (id, display_name, email)
 values (new.id, coalesce(new.raw_user_meta_data ->> 'display_name', ''), new.email);
 return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
 for each row execute procedure public.handle_new_user();
alter table public.profiles add column if not exists email text;
update public.profiles p set email = u.email from auth.users u where p.id = u.id and p.email is distinct from u.email;
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'); $$;
create table if not exists public.capsules (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check (char_length(title) between 1 and 160),
 recipient text not null default 'Just me',
 unlock_date date not null,
 visibility text not null default 'private' check (visibility in ('private','shared')),
 memory_type text not null default 'letter',
 status text not null default 'sealed' check (status in ('sealed','opened')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.capsule_contents (
 capsule_id uuid primary key references public.capsules(id) on delete cascade,
 message text not null default '',
 updated_at timestamptz not null default now()
);
create index if not exists capsules_user_id_idx on public.capsules(user_id);
create index if not exists capsules_unlock_date_idx on public.capsules(unlock_date);
alter table public.profiles enable row level security;
alter table public.capsules enable row level security;
alter table public.capsule_contents enable row level security;
drop policy if exists "Profiles readable by owner or admin" on public.profiles;
create policy "Profiles readable by owner or admin" on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
drop policy if exists "Owners update own profile" on public.profiles;
create policy "Owners update own profile" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
drop policy if exists "Users read own capsules; admins read all" on public.capsules;
create policy "Users read own capsules; admins read all" on public.capsules for select to authenticated using (user_id = auth.uid() or public.is_admin());
drop policy if exists "Users create own capsules" on public.capsules;
create policy "Users create own capsules" on public.capsules for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "Users update own capsules; admins update all" on public.capsules;
create policy "Users update own capsules; admins update all" on public.capsules for update to authenticated using (user_id = auth.uid() or public.is_admin()) with check (user_id = auth.uid() or public.is_admin());
drop policy if exists "Users delete own capsules; admins delete all" on public.capsules;
create policy "Users delete own capsules; admins delete all" on public.capsules for delete to authenticated using (user_id = auth.uid() or public.is_admin());
drop policy if exists "Users manage contents for own capsules; admins manage all" on public.capsule_contents;
create policy "Users manage contents for own capsules; admins manage all" on public.capsule_contents for all to authenticated
 using (exists (select 1 from public.capsules c where c.id = capsule_id and (c.user_id = auth.uid() or public.is_admin())))
 with check (exists (select 1 from public.capsules c where c.id = capsule_id and (c.user_id = auth.uid() or public.is_admin())));
revoke update on public.profiles from authenticated;
grant update (display_name, updated_at) on public.profiles to authenticated;
grant select on public.profiles, public.capsules, public.capsule_contents to authenticated;
grant insert, update, delete on public.capsules, public.capsule_contents to authenticated;
-- Promote an account only after signup and email verification:
-- update public.profiles p set role = 'admin' from auth.users u
-- where p.id = u.id and u.email = 'YOUR_ADMIN_EMAIL';
