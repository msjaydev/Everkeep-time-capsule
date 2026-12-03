alter table public.capsules
  add column if not exists recipient text not null default 'Just me',
  add column if not exists visibility text not null default 'private'
    check (visibility in ('private', 'shared')),
  add column if not exists memory_type text not null default 'letter';
