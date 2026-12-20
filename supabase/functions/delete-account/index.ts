import { createClient } from 'npm:@supabase/supabase-js@2'

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  })

function serviceKey(): string {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  if (legacy) return legacy
  try {
    return JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}').default ?? ''
  } catch (_) {
    return ''
  }
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)

  const authHeader = req.headers.get('Authorization') ?? ''
  if (!authHeader.startsWith('Bearer ')) return json({ error: 'unauthorized' }, 401)
  const jwt = authHeader.slice('Bearer '.length).trim()

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? ''
  const key = serviceKey()
  if (!supabaseUrl || !key) return json({ error: 'server_not_configured' }, 500)

  const admin = createClient(supabaseUrl, key, {
    auth: { persistSession: false, autoRefreshToken: false },
  })

  // Resolve the caller from their own access token.
  const { data: userData, error: userError } = await admin.auth.getUser(jwt)
  const user = userData?.user
  if (userError || !user) return json({ error: 'unauthorized' }, 401)

  // Anonymous guest identities are intentionally not deletable from this route.
  // The in-app delete button is shown only for permanent email accounts.
  if (!user.email) return json({ error: 'permanent_account_required' }, 400)

  const { error: deleteError } = await admin.auth.admin.deleteUser(user.id)
  if (deleteError) return json({ error: 'delete_failed' }, 500)
  return json({ ok: true })
})
