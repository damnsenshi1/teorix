-- Finds the living account behind the tag sent to Google Play with a purchase:
-- sha256("teorix:<user id>"). Used only by the play-verify edge function.
create or replace function public.account_by_play_tag(tag text)
returns table (id uuid, is_anonymous boolean)
language sql stable security definer set search_path = ''
as $$
  select u.id, coalesce(u.is_anonymous, false)
  from auth.users u
  where encode(sha256(convert_to('teorix:' || u.id::text, 'UTF8')), 'hex') = tag
    and u.deleted_at is null
  limit 1
$$;
revoke all on function public.account_by_play_tag(text) from public, anon, authenticated;
grant execute on function public.account_by_play_tag(text) to service_role;
