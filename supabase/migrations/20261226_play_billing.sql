-- Google Play Billing (replaces RevenueCat).
-- Purchases are written only by the edge functions play-verify / play-rtdn
-- after checking them with the Google Play Developer API.

create table if not exists public.play_purchases (
  purchase_token text primary key,
  user_id uuid references auth.users(id) on delete set null,
  product_id text not null,
  kind text not null check (kind in ('inapp', 'subs')),
  base_plan_id text,
  offer_id text,
  -- active | pending | canceled | grace | on_hold | paused | expired | revoked | replaced
  state text not null,
  entitled boolean not null default false,
  expiry_time timestamptz,
  auto_renewing boolean,
  acknowledged boolean not null default false,
  order_id text,
  obfuscated_account_id text,
  linked_purchase_token text,
  test_purchase boolean not null default false,
  raw jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists play_purchases_user on public.play_purchases(user_id);
create index if not exists play_purchases_obfuscated on public.play_purchases(obfuscated_account_id);

-- Service role only: no client policies at all.
alter table public.play_purchases enable row level security;
revoke all on public.play_purchases from anon, authenticated;
