// Verifies a Google Play purchase for the signed-in user and grants Plus/Pro.
// Called by the app after every purchase / restore. verify_jwt = true.
import {
  accountTag, acknowledge, admin, fetchAny, json, PLUS, PRO, recomputeEntitlement, saveRecord,
} from '../_shared/play.ts'

async function isAnonymous(db: ReturnType<typeof admin>, userId: string): Promise<boolean> {
  const { data, error } = await db.auth.admin.getUserById(userId)
  if (error || !data?.user) return true // deleted account: free to move
  return !!(data.user as { is_anonymous?: boolean }).is_anonymous
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json(405, { state: 'error', error: 'method_not_allowed' })
  try {
    const db = admin()
    const jwt = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '')
    const { data: auth } = await db.auth.getUser(jwt)
    const uid = auth?.user?.id
    if (!uid) return json(401, { state: 'error', error: 'not_signed_in' })

    const body = await req.json().catch(() => ({}))
    const productId = String(body.productId ?? '')
    const token = String(body.purchaseToken ?? '')
    if (![PLUS, PRO].includes(productId) || token.length < 10 || token.length > 4096) {
      return json(400, { state: 'error', error: 'bad_request' })
    }

    const rec = await fetchAny(productId, token)
    if (!rec) return json(200, { state: 'invalid' })

    // One purchase belongs to one TeoriX account. It may move only away from
    // an anonymous (guest) account, e.g. when the guest later signs in.
    const { data: existing } = await db.from('play_purchases')
      .select('user_id').eq('purchase_token', token).maybeSingle()
    const previousOwner: string | null = existing?.user_id ?? null
    if (previousOwner && previousOwner !== uid) {
      if (!(await isAnonymous(db, previousOwner))) {
        return json(200, { state: 'owned_by_other_account' })
      }
    }
    // A purchase made with another account's tag and never claimed by it is
    // still accepted (first verified claim wins), but record the mismatch.
    const tagMatches = !rec.obfuscated_account_id || rec.obfuscated_account_id === (await accountTag(uid))

    if (rec.state === 'pending') {
      await saveRecord(db, rec, uid)
      return json(200, { state: 'pending' })
    }

    if (rec.entitled) rec.acknowledged = await acknowledge(rec)
    await saveRecord(db, rec, uid)
    const ent = await recomputeEntitlement(db, uid)
    if (previousOwner && previousOwner !== uid) await recomputeEntitlement(db, previousOwner)

    if (!rec.entitled) return json(200, { state: 'inactive', purchaseState: rec.state, ...ent })
    return json(200, { state: 'granted', acknowledged: rec.acknowledged, tagMatches, ...ent })
  } catch (e) {
    console.error('play-verify', e)
    const msg = e instanceof Error ? e.message : String(e)
    return json(500, { state: 'error', error: msg.startsWith('service_account') ? 'server_not_configured' : 'verify_failed' })
  }
})
