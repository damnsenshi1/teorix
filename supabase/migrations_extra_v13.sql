-- TeoriX v1.3 additions (live in the old shared project, missing from FULL_SCHEMA_V12)

create table if not exists public.app_releases (
  id bigint generated always as identity primary key,
  platform text not null,
  channel text not null default 'stable',
  version_name text not null,
  version_code integer not null,
  title text not null default 'Yeni sürüm hazır',
  notes text not null default '',
  apk_url text,
  store_url text,
  delivery text not null default 'direct' check (delivery in ('direct','store')),
  mandatory boolean not null default false,
  active boolean not null default true,
  published_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
alter table public.app_releases enable row level security;
drop policy if exists "public read active releases" on public.app_releases;
create policy "public read active releases" on public.app_releases
  for select to anon, authenticated using (active = true);
create index if not exists app_releases_lookup
  on public.app_releases(platform, channel, active, version_code desc);

-- New auth users get a TeoriX profile + free entitlement row.
create or replace function public.handle_new_teorix_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles(user_id, display_name, ui_locale, study_locale, active_country_id)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name',''), 'tr', 'tr', 'tr')
  on conflict (user_id) do nothing;

  insert into public.entitlements(user_id, plan, plus_active, pro_active)
  values (new.id, 'free', false, false)
  on conflict (user_id) do nothing;

  return new;
end;
$$;
revoke execute on function public.handle_new_teorix_user() from public, anon, authenticated;

drop trigger if exists on_auth_user_created_teorix on auth.users;
create trigger on_auth_user_created_teorix
  after insert on auth.users
  for each row execute function public.handle_new_teorix_user();
