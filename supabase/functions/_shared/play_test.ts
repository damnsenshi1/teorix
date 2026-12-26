// deno test --allow-env _shared/play_test.ts
import { deepStrictEqual } from 'node:assert'
const assertEquals = (a: unknown, b: unknown, m?: string) => deepStrictEqual(a, b, m)
import { fetchProduct, fetchSubscription } from './play.ts'

const { privateKey } = await crypto.subtle.generateKey(
  { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, true, ['sign'])
const pkcs8 = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey('pkcs8', privateKey))))
Deno.env.set('GOOGLE_PLAY_SERVICE_ACCOUNT_JSON', JSON.stringify({
  client_email: 'x@y.iam.gserviceaccount.com',
  private_key: `-----BEGIN PRIVATE KEY-----\n${pkcs8.match(/.{1,64}/g)!.join('\n')}\n-----END PRIVATE KEY-----\n`,
}))
let reply: { status: number; body: unknown } = { status: 200, body: {} }
globalThis.fetch = (async (url: string | URL) => {
  if (String(url).includes('oauth2')) return new Response(JSON.stringify({ access_token: 't', expires_in: 3600 }))
  return new Response(JSON.stringify(reply.body), { status: reply.status })
}) as typeof fetch

const future = new Date(Date.now() + 86400e3).toISOString()
const past = new Date(Date.now() - 86400e3).toISOString()
const sub = (state: string, expiry: string, extra: Record<string, unknown> = {}) => ({
  subscriptionState: state, acknowledgementState: 'ACKNOWLEDGEMENT_STATE_PENDING',
  lineItems: [{ productId: 'teorix_pro', expiryTime: expiry, autoRenewingPlan: { autoRenewEnabled: true }, offerDetails: { basePlanId: 'yearly', offerId: 'trial7' } }],
  ...extra,
})

Deno.test('active subscription is entitled', async () => {
  reply = { status: 200, body: sub('SUBSCRIPTION_STATE_ACTIVE', future, { testPurchase: {} }) }
  const r = (await fetchSubscription('tok'))!
  assertEquals([r.state, r.entitled, r.base_plan_id, r.offer_id, r.test_purchase], ['active', true, 'yearly', 'trial7', true])
})
Deno.test('canceled keeps access until expiry, then not', async () => {
  reply = { status: 200, body: sub('SUBSCRIPTION_STATE_CANCELED', future) }
  assertEquals((await fetchSubscription('tok'))!.entitled, true)
  reply = { status: 200, body: sub('SUBSCRIPTION_STATE_CANCELED', past) }
  assertEquals((await fetchSubscription('tok'))!.entitled, false)
})
Deno.test('grace yes; on hold, pending, expired no', async () => {
  for (const [s, want] of [['SUBSCRIPTION_STATE_IN_GRACE_PERIOD', true], ['SUBSCRIPTION_STATE_ON_HOLD', false],
    ['SUBSCRIPTION_STATE_PENDING', false], ['SUBSCRIPTION_STATE_EXPIRED', false]] as const) {
    reply = { status: 200, body: sub(s, future) }
    assertEquals((await fetchSubscription('tok'))!.entitled, want, s)
  }
})
Deno.test('one-time: purchased, pending, canceled', async () => {
  reply = { status: 200, body: { purchaseState: 0, acknowledgementState: 0, obfuscatedExternalAccountId: 'abc' } }
  let r = (await fetchProduct('teorix_plus', 'tok'))!
  assertEquals([r.state, r.entitled, r.acknowledged, r.obfuscated_account_id], ['active', true, false, 'abc'])
  reply = { status: 200, body: { purchaseState: 2 } }
  r = (await fetchProduct('teorix_plus', 'tok'))!
  assertEquals([r.state, r.entitled], ['pending', false])
  reply = { status: 200, body: { purchaseState: 1 } }
  assertEquals((await fetchProduct('teorix_plus', 'tok'))!.entitled, false)
})
Deno.test('unknown token returns null', async () => {
  reply = { status: 410, body: {} }
  assertEquals(await fetchSubscription('tok'), null)
})
