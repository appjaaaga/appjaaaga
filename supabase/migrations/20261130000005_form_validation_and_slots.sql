-- Public enquiry forms: validate input and block anonymous writes to internal fields.
drop policy "anyone creates lead" on leads;
create policy "anyone creates lead" on leads for insert with check (
  stage = 'enquiry' and owner_id is null and (profile_id is null or profile_id = auth.uid())
  and length(trim(name)) between 2 and 120
  and phone ~ '^\+?[0-9 ]{10,15}$'
  and (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')
);

drop policy "anyone books tour" on tours;
create policy "anyone books tour" on tours for insert with check (
  status = 'scheduled' and host_id is null and scheduled_at > now()
);

drop policy "anyone applies as partner" on partners;
create policy "anyone applies as partner" on partners for insert with check (
  stage = 'enquiry' and revenue_share_pct is null and royalty_pct is null
  and minimum_guarantee is null and bank_account is null
  and length(trim(name)) between 2 and 120
  and (phone is null or phone ~ '^\+?[0-9 ]{10,15}$')
  and (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$')
);

-- Booked-time lookups are for signed-in members only.
revoke execute on function busy_slots(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function busy_slots(uuid, timestamptz, timestamptz) to authenticated;
