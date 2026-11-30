// Sends an agreement PDF to Leegality for e-signing. Called by staff (JWT required).
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

const LEEGALITY_URL = Deno.env.get('LEEGALITY_BASE_URL') ?? 'https://sandbox.leegality.com';

function bytesToBase64(bytes: Uint8Array): string {
  let s = '';
  for (let i = 0; i < bytes.length; i += 0x8000) {
    s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(s);
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('Method not allowed', { status: 405 });
  const { agreement_id } = await req.json().catch(() => ({}));
  if (!agreement_id) return Response.json({ error: 'agreement_id required' }, { status: 400 });

  const url = Deno.env.get('SUPABASE_URL')!;
  const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const userClient = createClient(url, anon, {
    global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
  });
  const admin = createClient(url, service);

  // The user's client applies RLS, so only staff who can write this agreement get through.
  const { data: agreement, error } = await userClient
    .from('agreements')
    .select('id, status, pdf_storage_path, profile_id')
    .eq('id', agreement_id)
    .single();
  if (error || !agreement) return Response.json({ error: 'Agreement not found' }, { status: 404 });
  if (!agreement.pdf_storage_path) {
    return Response.json({ error: 'Upload the agreement PDF first' }, { status: 400 });
  }
  if (agreement.status !== 'draft') {
    return Response.json({ error: 'Agreement already sent' }, { status: 409 });
  }

  const { data: profile } = await admin
    .from('profiles')
    .select('full_name, email, phone')
    .eq('id', agreement.profile_id)
    .single();
  if (!profile?.email && !profile?.phone) {
    return Response.json({ error: 'Member needs an email or phone' }, { status: 400 });
  }

  const { data: file, error: dlErr } = await admin.storage
    .from('agreements')
    .download(agreement.pdf_storage_path);
  if (dlErr || !file) return Response.json({ error: 'Could not read the PDF' }, { status: 500 });
  const pdfBase64 = bytesToBase64(new Uint8Array(await file.arrayBuffer()));

  const res = await fetch(`${LEEGALITY_URL}/api/v3.0/sign/request`, {
    method: 'POST',
    headers: {
      'X-Auth-Token': Deno.env.get('LEEGALITY_TOKEN')!,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      profileId: Deno.env.get('LEEGALITY_PROFILE_ID')!,
      file: { name: `agreement-${agreement.id}.pdf`, file: pdfBase64 },
      invitees: [{
        name: profile.full_name ?? 'Member',
        ...(profile.email ? { email: profile.email } : {}),
        ...(profile.phone ? { phone: profile.phone } : {}),
      }],
    }),
  });
  const body = await res.json().catch(() => null);
  const documentId = body?.data?.documentId;
  if (!res.ok || !documentId) {
    console.error('leegality error', res.status, JSON.stringify(body));
    return Response.json({ error: 'E-sign provider rejected the request' }, { status: 502 });
  }

  // Service role updates the row: members/staff should not set esign fields directly.
  const { error: upErr } = await admin
    .from('agreements')
    .update({ status: 'sent', esign_provider: 'leegality', esign_ref: documentId })
    .eq('id', agreement.id);
  if (upErr) return Response.json({ error: 'Sent, but could not save status' }, { status: 500 });

  return Response.json({ ok: true, document_id: documentId });
});
