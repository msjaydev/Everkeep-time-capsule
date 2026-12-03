create table if not exists public.site_settings (
  key text primary key, value jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(), updated_by uuid references public.profiles(id) on delete set null
);
alter table public.site_settings enable row level security;
drop policy if exists "Admins manage site settings" on public.site_settings;
create policy "Admins manage site settings" on public.site_settings for all to authenticated using (public.is_admin()) with check (public.is_admin());
create table if not exists public.capsule_reports (
  id uuid primary key default gen_random_uuid(),
  capsule_id uuid references public.capsules(id) on delete set null,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null, details text not null default '',
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  admin_notes text not null default '', reviewed_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists capsule_reports_status_created_idx on public.capsule_reports(status, created_at desc);
alter table public.capsule_reports enable row level security;
drop policy if exists "Users can submit capsule reports" on public.capsule_reports;
create policy "Users can submit capsule reports" on public.capsule_reports for insert to authenticated with check (reporter_id = auth.uid());
drop policy if exists "Users can view own reports" on public.capsule_reports;
create policy "Users can view own reports" on public.capsule_reports for select to authenticated using (reporter_id = auth.uid() or public.is_admin());
drop policy if exists "Admins manage capsule reports" on public.capsule_reports;
create policy "Admins manage capsule reports" on public.capsule_reports for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "Users can add contents to own capsules" on public.capsule_contents;
create policy "Owners and admins can add capsule contents" on public.capsule_contents for insert to authenticated with check (
  exists (select 1 from public.capsules c where c.id = capsule_contents.capsule_id and (c.user_id = auth.uid() or public.is_admin()))
);
drop policy if exists "Admins manage all capsule media" on storage.objects;
create policy "Admins manage all capsule media" on storage.objects for all to authenticated
using (bucket_id = 'capsule-media' and public.is_admin())
with check (bucket_id = 'capsule-media' and public.is_admin());
create or replace function public.set_user_role(target_user_id uuid, new_role text)
returns void language plpgsql security definer set search_path = ''
as $$
declare admin_count integer;
begin
  if not public.is_admin() then raise exception 'Administrator access required'; end if;
  if new_role not in ('user','admin') then raise exception 'Invalid role'; end if;
  if target_user_id = (select auth.uid()) then raise exception 'You cannot change your own administrator role'; end if;
  if new_role = 'user' then
    select count(*) into admin_count from public.profiles where role = 'admin';
    if exists (select 1 from public.profiles where id = target_user_id and role = 'admin') and admin_count <= 1 then
      raise exception 'The last administrator cannot be demoted';
    end if;
  end if;
  update public.profiles set role = new_role, updated_at = now() where id = target_user_id;
  if not found then raise exception 'User not found'; end if;
end;
$$;
revoke all on function public.set_user_role(uuid,text) from public, anon;
grant execute on function public.set_user_role(uuid,text) to authenticated;
grant select, insert, update, delete on public.site_settings, public.capsule_reports to authenticated;
