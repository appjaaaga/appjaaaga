-- Remembers each Cashfree payment link we create, so the app can ask Cashfree
-- for its status (payment-sync) even when the webhook does not arrive.
create table if not exists payment_links (
  link_id text primary key,
  profile_id uuid not null references profiles(id),
  invoice_ids uuid[] not null,
  amount numeric(12,2) not null,
  status text not null default 'created',
  created_at timestamptz not null default now()
);

alter table payment_links enable row level security;

create policy "member reads own payment links" on payment_links
  for select using (profile_id = auth.uid() or is_hq());
