// Receives Leegality webhook events. Public endpoint, so it checks a shared token in the URL.
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 });

  const expected = Deno.env.get('LEEGALITY_WEBHOOK_TOKEN');
  const given = new URL(req.url).searchParams.get('token');
  if (!expected || given !== expected) return new Response('Unauthorized', { status: 401 });

  const payload = await req.json().catch(() => null);
  // Field names are not documented in the API reference; confirm with a sandbox webhook before go-live.
  const documentId = payload?.documentId ?? payload?.data?.documentId;
  const eventType = String(payload?.eventType ?? payload?.event ?? '').toLowerCase();
  if (!documentId) return new Response('No document id', { status: 400 });

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

  if (eventType.includes('sign') && !eventType.includes('reject')) {
    await admin
      .from('agreements')
      .update({ status: 'signed', signed_at: new Date().toISOString() })
      .eq('esign_provider', 'leegality')
      .eq('esign_ref', documentId)
      .eq('status', 'sent');
  }

  return new Response('ok', { status: 200 });
});
