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

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: links } = await admin
    .from("payment_links")
    .select("link_id, profile_id, invoice_ids")
    .eq("profile_id", user.user.id)
    .eq("status", "created")
    .limit(20);

  const base = Deno.env.get("CASHFREE_ENV") === "production"
    ? "https://api.cashfree.com/pg"
    : "https://sandbox.cashfree.com/pg";
  let updated = 0;

  for (const link of links ?? []) {
    const res = await fetch(`${base}/links/${link.link_id}`, {
      headers: {
        "x-api-version": "2026-01-01",
        "x-client-id": Deno.env.get("CASHFREE_CLIENT_ID")!,
        "x-client-secret": Deno.env.get("CASHFREE_CLIENT_SECRET")!,
      },
    });
    const out = await res.json().catch(() => ({}));
    if (!res.ok) continue;
    const status = String(out.link_status ?? "");
    const paid = Number(out.link_amount_paid ?? 0);
    if (!["PAID", "PARTIALLY_PAID"].includes(status) || !(paid > 0)) continue;

    // Record only what is not yet recorded for this link, spread oldest invoice first.
    const { data: earlier } = await admin
      .from("payments")
      .select("amount")
      .eq("gateway", "cashfree")
      .like("gateway_ref", `${link.link_id}:%`);
    let remaining = paid - (earlier ?? []).reduce((sum, p) => sum + Number(p.amount), 0);
    const { data: invoices } = await admin
      .from("invoices")
      .select("id, total, amount_paid")
      .in("id", link.invoice_ids)
      .order("issue_date", { ascending: true });
    for (const inv of invoices ?? []) {
      if (remaining <= 0) break;
      const due = Number(inv.total) - Number(inv.amount_paid);
      const pay = Math.round(Math.min(due, remaining) * 100) / 100;
      if (!(pay > 0)) continue;
      const { error } = await admin.from("payments").insert({
        invoice_id: inv.id,
        profile_id: link.profile_id,
        amount: pay,
        method: "online",
        gateway: "cashfree",
        gateway_ref: `${link.link_id}:${paid}:${inv.id}`,
      });
      if (error && error.code !== "23505") return json({ error: "could not record" }, 500);
      remaining = Math.round((remaining - pay) * 100) / 100;
      updated++;
    }
    await admin.from("payment_links").update({ status: status.toLowerCase() }).eq("link_id", link.link_id);
  }
  return json({ updated });
});
