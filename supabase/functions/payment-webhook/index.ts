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
  // Log every verified event so the real Cashfree payload can be read in function logs.
  console.log("cashfree event", evt?.type, raw.slice(0, 4000));
  const link = evt?.data;
  if (evt?.type !== "PAYMENT_LINK_EVENT" || !["PAID", "PARTIALLY_PAID"].includes(link?.link_status)) {
    return new Response("ignored", { status: 200 });
  }
  const notes = link.link_notes ?? {};
  const invoiceIds: string[] = notes.invoice_ids
    ? String(notes.invoice_ids).split(",").filter(Boolean)
    : notes.invoice_id ? [notes.invoice_id] : [];
  const profileId = notes.profile_id;
  if (invoiceIds.length === 0 || !profileId) return new Response("no invoice reference", { status: 200 });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  // Amount already recorded for this link (gateway_ref starts with the link id).
  const { data: earlier } = await db
    .from("payments")
    .select("amount")
    .eq("gateway", "cashfree")
    .like("gateway_ref", `${link.link_id}:%`);
  const recorded = (earlier ?? []).reduce((sum, p) => sum + Number(p.amount), 0);
  let remaining = Number(link.link_amount_paid) - recorded;
  if (!(remaining > 0)) return new Response("already recorded", { status: 200 });

  // Spread the money over the invoices, oldest first.
  const { data: invoices } = await db
    .from("invoices")
    .select("id, total, amount_paid")
    .in("id", invoiceIds)
    .order("issue_date", { ascending: true });
  for (const inv of invoices ?? []) {
    if (remaining <= 0) break;
    const due = Number(inv.total) - Number(inv.amount_paid);
    const pay = Math.round(Math.min(due, remaining) * 100) / 100;
    if (!(pay > 0)) continue;
    const { error } = await db.from("payments").insert({
      invoice_id: inv.id,
      profile_id: profileId,
      amount: pay,
      method: "online",
      gateway: "cashfree",
      gateway_ref: `${link.link_id}:${link.link_amount_paid}:${inv.id}`,
    });
    if (error && error.code !== "23505") return new Response("could not record", { status: 500 });
    remaining = Math.round((remaining - pay) * 100) / 100;
  }
  return new Response("ok", { status: 200 });
});
