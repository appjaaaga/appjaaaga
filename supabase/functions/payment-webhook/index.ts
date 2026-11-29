import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const enc = new TextEncoder();

async function signatureMatches(raw: string, timestamp: string, signature: string, secret: string) {
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, enc.encode(timestamp + raw));
  const expected = btoa(String.fromCharCode(...new Uint8Array(mac)));
  if (expected.length !== signature.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ signature.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  const raw = await req.text();
  const signature = req.headers.get("x-webhook-signature") ?? "";
  const timestamp = req.headers.get("x-webhook-timestamp") ?? "";
  const secret = Deno.env.get("CASHFREE_CLIENT_SECRET")!;
  if (!signature || !timestamp || !(await signatureMatches(raw, timestamp, signature, secret))) {
    return new Response("bad signature", { status: 401 });
  }

  const evt = JSON.parse(raw);
  const link = evt?.data;
  if (evt?.type !== "PAYMENT_LINK_EVENT" || !["PAID", "PARTIALLY_PAID"].includes(link?.link_status)) {
    return new Response("ignored", { status: 200 });
  }
  const invoiceId = link.link_notes?.invoice_id;
  const profileId = link.link_notes?.profile_id;
  if (!invoiceId || !profileId) return new Response("no invoice reference", { status: 200 });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: earlier } = await db
    .from("payments")
    .select("amount")
    .eq("invoice_id", invoiceId)
    .eq("gateway", "cashfree");
  const recorded = (earlier ?? []).reduce((sum, p) => sum + Number(p.amount), 0);
  const newlyPaid = Number(link.link_amount_paid) - recorded;
  if (!(newlyPaid > 0)) return new Response("already recorded", { status: 200 });

  const { error } = await db.from("payments").insert({
    invoice_id: invoiceId,
    profile_id: profileId,
    amount: newlyPaid,
    method: "online",
    gateway: "cashfree",
    gateway_ref: `${link.link_id}:${link.link_amount_paid}`,
  });
  if (error && error.code !== "23505") return new Response("could not record", { status: 500 });
  return new Response("ok", { status: 200 });
});
