// Shared Google Play Billing logic for play-verify and play-rtdn.
//
// Requires the secret GOOGLE_PLAY_SERVICE_ACCOUNT_JSON (service account with
// "View financial data" + "Manage orders and subscriptions" in Play Console).
// The key never leaves the server.
import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2'
import { importPKCS8, SignJWT } from 'npm:jose@5'

export const PACKAGE = 'com.senshilabs.teorix'
export const PLUS = 'teorix_plus'
export const PRO = 'teorix_pro'
const API = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE}/purchases`

export function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
}

export function admin(): SupabaseClient {
  const url = Deno.env.get('SUPABASE_URL') ?? ''
  let key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  if (!key) {
    try { key = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}').default ?? '' } catch (_) { key = '' }
  }
  if (!url || !key) throw new Error('server_not_configured')
  return createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
}

// ---------------------------------------------------------------- auth ----
let cached: { token: string; exp: number } | null = null

async function accessToken(): Promise<string> {
  if (cached && cached.exp - 60 > Date.now() / 1000) return cached.token
  const raw = Deno.env.get('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON') ?? ''
  if (!raw) throw new Error('service_account_missing')
  const sa = JSON.parse(raw)
  const now = Math.floor(Date.now() / 1000)
  const key = await importPKCS8(sa.private_key, 'RS256')
  const assertion = await new SignJWT({ scope: 'https://www.googleapis.com/auth/androidpublisher' })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(sa.client_email)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key)
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
  })
  if (!res.ok) throw new Error(`google_auth_failed_${res.status}`)
  const data = await res.json()
  cached = { token: data.access_token, exp: now + (data.expires_in ?? 3600) }
  return cached.token
}

async function google(path: string, method = 'GET'): Promise<{ status: number; body: any }> {
  const res = await fetch(`${API}/${path}`, {
    method,
    headers: { authorization: `Bearer ${await accessToken()}`, 'content-type': 'application/json' },
    body: method === 'POST' ? '{}' : undefined,
  })
  const text = await res.text()
  let body: any = {}
  try { body = text ? JSON.parse(text) : {} } catch (_) { body = { raw: text } }
  return { status: res.status, body }
}

// ----------------------------------------------------- normalised record ----
export type PurchaseRecord = {
  purchase_token: string
  product_id: string
  kind: 'inapp' | 'subs'
  base_plan_id: string | null
  offer_id: string | null
  state: string
  entitled: boolean
  expiry_time: string | null
  auto_renewing: boolean | null
  acknowledged: boolean
  order_id: string | null
  obfuscated_account_id: string | null
  linked_purchase_token: string | null
  test_purchase: boolean
  raw: unknown
}

/** Asks Google for the current state of a one-time product purchase. */
export async function fetchProduct(productId: string, token: string): Promise<PurchaseRecord | null> {
  const r = await google(`products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}`)
  if (r.status === 404 || r.status === 410) return null
  if (r.status !== 200) throw new Error(`google_product_${r.status}`)
  const b = r.body
  // purchaseState: 0 purchased, 1 canceled, 2 pending
  const ps = Number(b.purchaseState ?? 0)
  const state = ps === 0 ? 'active' : ps === 2 ? 'pending' : 'revoked'
  return {
    purchase_token: token,
    product_id: productId,
    kind: 'inapp',
    base_plan_id: null,
    offer_id: null,
    state,
    entitled: state === 'active',
    expiry_time: null,
    auto_renewing: null,
    acknowledged: Number(b.acknowledgementState ?? 0) === 1,
    order_id: b.orderId ?? null,
    obfuscated_account_id: b.obfuscatedExternalAccountId ?? null,
    linked_purchase_token: null,
    test_purchase: Number(b.purchaseType ?? -1) === 0,
    raw: b,
  }
}

/** Asks Google for the current state of a subscription (subscriptionsv2). */
export async function fetchSubscription(token: string): Promise<PurchaseRecord | null> {
  const r = await google(`subscriptionsv2/tokens/${encodeURIComponent(token)}`)
  if (r.status === 404 || r.status === 410) return null
  if (r.status !== 200) throw new Error(`google_subscription_${r.status}`)
  const b = r.body
  const line = (b.lineItems ?? []).find((l: any) => l.productId === PRO) ?? (b.lineItems ?? [])[0] ?? {}
  const expiry = line.expiryTime ?? null
  const future = expiry ? Date.parse(expiry) > Date.now() : false
  const map: Record<string, string> = {
    SUBSCRIPTION_STATE_ACTIVE: 'active',
    SUBSCRIPTION_STATE_IN_GRACE_PERIOD: 'grace',
    SUBSCRIPTION_STATE_ON_HOLD: 'on_hold',
    SUBSCRIPTION_STATE_PAUSED: 'paused',
    SUBSCRIPTION_STATE_CANCELED: 'canceled',
    SUBSCRIPTION_STATE_EXPIRED: 'expired',
    SUBSCRIPTION_STATE_PENDING: 'pending',
    SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED: 'expired',
  }
  const state = map[b.subscriptionState] ?? 'expired'
  // Canceled = auto-renew turned off; access continues until expiry.
  const entitled = (state === 'active' || state === 'grace' || state === 'canceled') && future
  return {
    purchase_token: token,
    product_id: line.productId ?? PRO,
    kind: 'subs',
    base_plan_id: line.offerDetails?.basePlanId ?? null,
    offer_id: line.offerDetails?.offerId ?? null,
    state,
    entitled,
    expiry_time: expiry,
    auto_renewing: line.autoRenewingPlan ? (line.autoRenewingPlan.autoRenewEnabled ?? true) : null,
    acknowledged: b.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
    order_id: b.latestOrderId ?? null,
    obfuscated_account_id: b.externalAccountIdentifiers?.obfuscatedExternalAccountId ?? null,
    linked_purchase_token: b.linkedPurchaseToken ?? null,
    test_purchase: !!b.testPurchase,
    raw: b,
  }
}

export async function fetchAny(productId: string, token: string): Promise<PurchaseRecord | null> {
  return productId === PRO ? await fetchSubscription(token) : await fetchProduct(productId, token)
}

/** Acknowledges a verified purchase (required within 3 days or Google refunds it). */
export async function acknowledge(rec: PurchaseRecord): Promise<boolean> {
  if (rec.acknowledged || !rec.entitled) return rec.acknowledged
  const path = rec.kind === 'subs'
    ? `subscriptions/${encodeURIComponent(rec.product_id)}/tokens/${encodeURIComponent(rec.purchase_token)}:acknowledge`
    : `products/${encodeURIComponent(rec.product_id)}/tokens/${encodeURIComponent(rec.purchase_token)}:acknowledge`
  const r = await google(path, 'POST')
  // 400 with "already acknowledged" also means done.
  const ok = r.status === 200 || r.status === 204 || JSON.stringify(r.body).includes('already')
  return ok
}

/** Same tag the app sends as obfuscatedAccountId: sha256("teorix:<uid>"). */
export async function accountTag(uid: string): Promise<string> {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`teorix:${uid}`))
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('')
}

/** Who an account tag or a saved purchase belongs to, as far as we know. */
export type Owner = { id: string; anonymous: boolean } | null

/**
 * May [uid] claim this purchase? [saved] is the account the purchase is already
 * stored under, [tagged] the living account whose tag Google returned.
 * A purchase leaves an account only when that account is a guest or deleted
 * (then the owner is null). Purchases without any tag (promo codes, very old
 * versions) go to the first signed-in account that proves the token.
 */
export function mayClaim(uid: string, saved: Owner, tagged: Owner): boolean {
  if (saved?.id === uid) return true
  if (saved && !saved.anonymous) return false
  if (tagged && tagged.id !== uid && !tagged.anonymous) return false
  return true
}

/** The living account that made the purchase, found by its tag. */
export async function ownerOfTag(db: SupabaseClient, tag: string | null): Promise<Owner> {
  if (!tag) return null
  const { data, error } = await db.rpc('account_by_play_tag', { tag })
  if (error) throw new Error(`tag_lookup_failed: ${error.message}`)
  const row = Array.isArray(data) ? data[0] : data
  return row?.id ? { id: String(row.id), anonymous: row.is_anonymous === true } : null
}

/** Saves the record, keeping the existing owner unless [userId] is given. */
export async function saveRecord(db: SupabaseClient, rec: PurchaseRecord, userId?: string | null) {
  const row: Record<string, unknown> = { ...rec, updated_at: new Date().toISOString() }
  if (userId !== undefined) row.user_id = userId
  const { error } = await db.from('play_purchases').upsert(row, { onConflict: 'purchase_token' })
  if (error) throw new Error(`db_save_failed: ${error.message}`)
  // An upgrade/resubscribe replaces the previous token.
  if (rec.linked_purchase_token) {
    await db.from('play_purchases')
      .update({ state: 'replaced', entitled: false, updated_at: new Date().toISOString() })
      .eq('purchase_token', rec.linked_purchase_token)
  }
}

/** Recomputes Plus/Pro for a user from their verified purchases. */
export async function recomputeEntitlement(db: SupabaseClient, userId: string) {
  const { data, error } = await db.from('play_purchases')
    .select('product_id, kind, entitled, expiry_time, auto_renewing, purchase_token, test_purchase')
    .eq('user_id', userId)
  if (error) throw new Error(`db_read_failed: ${error.message}`)
  const now = Date.now()
  const rows = data ?? []
  const plus = rows.some((r) => r.product_id === PLUS && r.entitled)
  const subs = rows.filter((r) => r.kind === 'subs' && r.entitled && r.expiry_time && Date.parse(r.expiry_time) > now)
  const pro = subs.length > 0
  const latest = subs.sort((a, b) => Date.parse(b.expiry_time!) - Date.parse(a.expiry_time!))[0]
  const plan = pro ? 'pro' : plus ? 'plus' : 'free'
  const { error: upErr } = await db.from('entitlements').upsert({
    user_id: userId,
    plan,
    plus_active: plus,
    pro_active: pro,
    product_id: pro ? PRO : plus ? PLUS : null,
    store: 'google_play',
    environment: rows.some((r) => r.entitled && r.test_purchase) ? 'test' : 'production',
    will_renew: latest?.auto_renewing ?? null,
    expires_at: latest?.expiry_time ?? null,
    last_event_id: latest?.purchase_token?.slice(0, 32) ?? null,
    verified_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
  }, { onConflict: 'user_id' })
  if (upErr) throw new Error(`entitlement_update_failed: ${upErr.message}`)
  return { plan, plus, pro }
}
