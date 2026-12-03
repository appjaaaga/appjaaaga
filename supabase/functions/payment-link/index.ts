import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const cors = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "content-type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return json({ error: "method not allowed" }, 405);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: user, error: userErr } = await db.auth.getUser();
  if (userErr || !user.user) return json({ error: "sign in required" }, 401);

  // Accepts one invoice (invoice_id) or several (invoice_ids) to pay in one link.
  const body = await req.json().catch(() => ({}));
  const ids: string[] = Array.isArray(body.invoice_ids)
    ? body.invoice_ids
    : typeof body.invoice_id === "string" ? [body.invoice_id] : [];
  const uniqueIds = [...new Set(ids.filter((x) => typeof x === "string" && x))];
  if (uniqueIds.length === 0 || uniqueIds.length > 20) return json({ error: "invoice_ids required" }, 400);

  const { data: invoices } = await db
    .from("invoices")
    .select("id, number, total, amount_paid, profile_id")
    .in("id", uniqueIds);
  if (!invoices || invoices.length !== uniqueIds.length) return json({ error: "invoice not found" }, 404);

  const profileIds = new Set(invoices.map((i) => i.profile_id));
  if (profileIds.size !== 1) return json({ error: "invoices must belong to one member" }, 400);
  const profileId = invoices[0].profile_id;

  const due = invoices.reduce((sum, i) => sum + (Number(i.total) - Number(i.amount_paid)), 0);
  if (!(due > 0)) return json({ error: "nothing due" }, 400);

  const { data: profile } = await db
    .from("profiles")
    .select("full_name, phone, email")
    .eq("id", profileId)
    .single();
  if (!profile?.phone) return json({ error: "add a phone number to your profile first" }, 400);

  const base = Deno.env.get("CASHFREE_ENV") === "production"
    ? "https://api.cashfree.com/pg"
    : "https://sandbox.cashfree.com/pg";
  const linkId = `inv${invoices[0].id.replace(/-/g, "").slice(0, 20)}${Date.now().toString(36)}`;
  const numbers = invoices.map((i) => i.number).join(", ");

  const res = await fetch(`${base}/links`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-api-version": "2026-01-01",
      "x-client-id": Deno.env.get("CASHFREE_CLIENT_ID")!,
      "x-client-secret": Deno.env.get("CASHFREE_CLIENT_SECRET")!,
    },
    body: JSON.stringify({
      link_id: linkId,
      link_amount: Math.round(due * 100) / 100,
      link_currency: "INR",
      link_purpose: `JAAAGA invoice ${numbers}`.slice(0, 200),
      customer_details: {
        customer_name: profile.full_name ?? "JAAAGA member",
        customer_phone: profile.phone,
        customer_email: profile.email ?? undefined,
      },
      link_notes: { invoice_ids: uniqueIds.join(","), profile_id: profileId },
      link_notify: { send_sms: false, send_email: false },
    }),
  });
  const out = await res.json().catch(() => ({}));
  if (!res.ok || !out.link_url) return json({ error: "payment link failed" }, 502);

  // Remember the link so payment-sync can check its status later.
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  await admin.from("payment_links").insert({
    link_id: linkId,
    profile_id: profileId,
    invoice_ids: uniqueIds,
    amount: Math.round(due * 100) / 100,
  });
  return json({ link_url: out.link_url });
});
