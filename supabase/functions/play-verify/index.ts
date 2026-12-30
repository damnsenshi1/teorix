// Verifies a Google Play purchase for the signed-in user and grants Plus/Pro.
// Called by the app after every purchase / restore. verify_jwt = true.
import {
  acknowledge, admin, fetchAny, json, mayClaim, ownerOfTag, PLUS, PRO, recomputeEntitlement, saveRecord,
  type Owner,
} from '../_shared/play.ts'

async function ownerById(db: ReturnType<typeof admin>, userId: string | null): Promise<Owner> {
  if (!userId) return null
  const { data, error } = await db.auth.admin.getUserById(userId)
  if (!data?.user) {
    // Only a missing account frees the purchase; any other error must not.
    if (error && error.status !== 404) throw new Error(`owner_lookup_failed: ${error.message}`)
    return null
  }
  return { id: userId, anonymous: !!(data.user as { is_anonymous?: boolean }).is_anonymous }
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

    // One purchase belongs to one TeoriX account: the account it is stored
    // under, or else the account whose tag was sent to Google when paying.
    // It may move only away from a guest or deleted account.
    const { data: existing, error: readError } = await db.from('play_purchases')
      .select('user_id').eq('purchase_token', token).maybeSingle()
    if (readError) throw new Error(`db_read_failed: ${readError.message}`)
    const previousOwner: string | null = existing?.user_id ?? null
    if (previousOwner !== uid) {
      const [saved, tagged] = await Promise.all([ownerById(db, previousOwner), ownerOfTag(db, rec.obfuscated_account_id)])
      if (!mayClaim(uid, saved, tagged)) return json(200, { state: 'owned_by_other_account' })
    }

    if (rec.state === 'pending') {
      await saveRecord(db, rec, uid)
      return json(200, { state: 'pending' })
    }

    if (rec.entitled) rec.acknowledged = await acknowledge(rec)
    await saveRecord(db, rec, uid)
    const ent = await recomputeEntitlement(db, uid)
    if (previousOwner && previousOwner !== uid) await recomputeEntitlement(db, previousOwner)

    if (!rec.entitled) return json(200, { state: 'inactive', purchaseState: rec.state, ...ent })
    return json(200, { state: 'granted', acknowledged: rec.acknowledged, ...ent })
  } catch (e) {
    console.error('play-verify', e)
    const msg = e instanceof Error ? e.message : String(e)
    return json(500, { state: 'error', error: msg.startsWith('service_account') ? 'server_not_configured' : 'verify_failed' })
  }
})
