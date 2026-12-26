-- One account, one phone: a revoked session loses database access immediately,
-- not only when its access token expires (up to 1 hour later).
create or replace function public.session_is_active()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from auth.sessions s
    where s.id = nullif(auth.jwt() ->> 'session_id', '')::uuid and s.user_id = auth.uid()
  );
$$;
revoke execute on function public.session_is_active() from public, anon;
grant execute on function public.session_is_active() to authenticated;

do $$
declare t text;
begin
  foreach t in array array['profiles','entitlements','user_progress_snapshots','billing_entitlements','ai_usage_daily'] loop
    execute format('drop policy if exists "active session only" on public.%I', t);
    execute format('create policy "active session only" on public.%I as restrictive for all to authenticated using ((select public.session_is_active())) with check ((select public.session_is_active()))', t);
  end loop;
end $$;
