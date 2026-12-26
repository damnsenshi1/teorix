// Google Play Real-time Developer Notifications (Pub/Sub push).
// Push endpoint: .../functions/v1/play-rtdn?token=<PLAY_RTDN_TOKEN>
// verify_jwt = false; authenticated by the shared secret token instead.
// Always re-reads the purchase from the Play Developer API; the notification
// itself is only a hint and is never trusted for granting access.
import {
  acknowledge, admin, fetchAny, json, PACKAGE, PLUS, PRO, recomputeEntitlement, saveRecord,
} from '../_shared/play.ts'

function safeEqual(a: string, b: string): boolean {
  if (!a || a.length !== b.length) return false
  let d = 0
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i)
  return d === 0
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' })
  const expected = Deno.env.get('PLAY_RTDN_TOKEN') ?? ''
  const given = new URL(req.url).searchParams.get('token') ?? ''
  if (!safeEqual(given, expected)) return json(401, { error: 'unauthorized' })

  let note: any
  try {
    const envelope = await req.json()
    const bin = atob(envelope?.message?.data ?? '')
    note = JSON.parse(new TextDecoder().decode(Uint8Array.from(bin, (c) => c.charCodeAt(0))))
  } catch (_) {
    return json(200, { ignored: 'unparseable' }) // ack so Pub/Sub doesn't retry forever
  }
  if (note?.packageName && note.packageName !== PACKAGE) return json(200, { ignored: 'other_package' })
  if (note?.testNotification) return json(200, { ok: 'test' })

  try {
    const db = admin()
    let token: string | undefined
    let productId: string | undefined
    let voided = false
    if (note.subscriptionNotification) {
      token = note.subscriptionNotification.purchaseToken
      productId = note.subscriptionNotification.subscriptionId ?? PRO
    } else if (note.oneTimeProductNotification) {
      token = note.oneTimeProductNotification.purchaseToken
      productId = note.oneTimeProductNotification.sku ?? PLUS
    } else if (note.voidedPurchaseNotification) {
      token = note.voidedPurchaseNotification.purchaseToken
      voided = true
    }
    if (!token) return json(200, { ignored: 'no_token' })

    const { data: existing } = await db.from('play_purchases')
      .select('user_id, product_id').eq('purchase_token', token).maybeSingle()
    const owner: string | null = existing?.user_id ?? null

    if (voided) {
      // Refund / chargeback / revoke: remove access immediately.
      if (existing) {
        await db.from('play_purchases')
          .update({ state: 'revoked', entitled: false, updated_at: new Date().toISOString() })
          .eq('purchase_token', token)
        if (owner) await recomputeEntitlement(db, owner)
      }
      return json(200, { ok: 'voided' })
    }

    if (![PLUS, PRO].includes(productId!)) return json(200, { ignored: 'unknown_product' })
    const rec = await fetchAny(productId!, token)
    if (!rec) return json(200, { ignored: 'not_found' })
    // Acknowledge only once we know which account it belongs to; otherwise
    // the app verifies (and acknowledges) it on next launch.
    if (owner && rec.entitled) rec.acknowledged = await acknowledge(rec)
    await saveRecord(db, rec)
    if (owner) await recomputeEntitlement(db, owner)
    return json(200, { ok: rec.state })
  } catch (e) {
    console.error('play-rtdn', e)
    return json(500, { error: 'retry' }) // Pub/Sub will redeliver
  }
})
