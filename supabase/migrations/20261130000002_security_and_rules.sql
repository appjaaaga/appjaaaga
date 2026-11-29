-- JAAAGA platform: access control (RLS) and billing rules.

-- ---------------------------------------------------------------------------
-- Role helpers
-- ---------------------------------------------------------------------------
create or replace function has_role(r app_role, c uuid default null)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from role_grants g
    where g.user_id = auth.uid()
      and g.role = r
      and (g.centre_id is null or c is null or g.centre_id = c)
  );
$$;

create or replace function is_hq() returns boolean
language sql stable security definer set search_path = public as $$
  select has_role('hq_admin');
$$;

-- Staff of a centre: operator, manager, finance or HQ.
create or replace function is_centre_staff(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select is_hq() or has_role('operator', c) or has_role('centre_manager', c) or has_role('finance', c);
$$;

-- Partner who owns or invests in a centre.
create or replace function is_centre_partner(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from centres ce
    join role_grants g on g.partner_id = ce.partner_id
    where ce.id = c and g.user_id = auth.uid()
      and g.role in ('franchise_partner', 'investor')
  );
$$;

-- New auth user -> profile row + member role.
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email, phone, full_name)
  values (new.id, new.email, new.phone, coalesce(new.raw_user_meta_data->>'full_name', ''));
  insert into role_grants (user_id, role) values (new.id, 'member');
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users for each row execute function handle_new_user();

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------
alter table partners enable row level security;
alter table centres enable row level security;
alter table companies enable row level security;
alter table profiles enable row level security;
alter table role_grants enable row level security;
alter table space_types enable row level security;
alter table spaces enable row level security;
alter table rate_cards enable row level security;
alter table plans enable row level security;
alter table coupons enable row level security;
alter table leads enable row level security;
alter table tours enable row level security;
alter table quotes enable row level security;
alter table bookings enable row level security;
alter table kyc_documents enable row level security;
alter table agreement_templates enable row level security;
alter table agreements enable row level security;
alter table billing_rules enable row level security;
alter table invoices enable row level security;
alter table invoice_lines enable row level security;
alter table payments enable row level security;
alter table account_status_log enable row level security;
alter table service_requests enable row level security;
alter table visitors enable row level security;
alter table partner_sites enable row level security;
alter table payouts enable row level security;
alter table referrals enable row level security;
alter table audit_log enable row level security;

-- Public catalogue: anyone (even signed out) can browse published centres and prices.
create policy "public reads published centres" on centres for select using (is_published or is_centre_staff(id) or is_centre_partner(id));
create policy "hq manages centres" on centres for all using (is_hq()) with check (is_hq());

create policy "public reads space types" on space_types for select using (true);
create policy "hq manages space types" on space_types for all using (is_hq()) with check (is_hq());

create policy "public reads spaces" on spaces for select using (
  exists (select 1 from centres c where c.id = centre_id and c.is_published) or is_centre_staff(centre_id));
create policy "staff manage spaces" on spaces for all using (is_centre_staff(centre_id)) with check (is_centre_staff(centre_id));

create policy "public reads rate cards" on rate_cards for select using (true);
create policy "hq manages rate cards" on rate_cards for all using (is_hq()) with check (is_hq());
create policy "public reads plans" on plans for select using (is_active or is_hq());
create policy "hq manages plans" on plans for all using (is_hq()) with check (is_hq());
create policy "hq manages coupons" on coupons for all using (is_hq()) with check (is_hq());

-- Profiles
create policy "self reads profile" on profiles for select using (id = auth.uid() or is_hq() or exists (
  select 1 from role_grants g where g.user_id = auth.uid() and g.role in ('operator','centre_manager','finance')));
create policy "self updates profile" on profiles for update using (id = auth.uid()) with check (id = auth.uid() and account_status = (select p.account_status from profiles p where p.id = auth.uid()));
create policy "hq updates profiles" on profiles for update using (is_hq()) with check (is_hq());

create policy "self reads own roles" on role_grants for select using (user_id = auth.uid() or is_hq());
create policy "hq manages roles" on role_grants for all using (is_hq()) with check (is_hq());

create policy "company members read company" on companies for select using (
  id = (select company_id from profiles where id = auth.uid()) or is_hq());
create policy "hq manages companies" on companies for all using (is_hq()) with check (is_hq());

-- Leads and tours: anyone may create an enquiry; staff see their centre's.
create policy "anyone creates lead" on leads for insert with check (true);
create policy "staff read leads" on leads for select using (is_hq() or (centre_id is not null and is_centre_staff(centre_id)) or profile_id = auth.uid());
create policy "staff update leads" on leads for update using (is_hq() or is_centre_staff(centre_id));

create policy "anyone books tour" on tours for insert with check (true);
create policy "staff read tours" on tours for select using (is_centre_staff(centre_id) or exists (
  select 1 from leads l where l.id = lead_id and l.profile_id = auth.uid()));
create policy "staff update tours" on tours for update using (is_centre_staff(centre_id));

create policy "quote visible to lead or staff" on quotes for select using (is_centre_staff(centre_id) or exists (
  select 1 from leads l where l.id = lead_id and l.profile_id = auth.uid()));
create policy "staff write quotes" on quotes for all using (is_centre_staff(centre_id)) with check (is_centre_staff(centre_id));

-- Bookings: members create their own unless restricted/blocked.
create policy "member reads own bookings" on bookings for select using (profile_id = auth.uid() or is_centre_staff(centre_id) or is_centre_partner(centre_id));
create policy "active member books" on bookings for insert with check (
  profile_id = auth.uid()
  and (select account_status from profiles where id = auth.uid()) = 'active');
create policy "member cancels own" on bookings for update using (profile_id = auth.uid()) with check (profile_id = auth.uid() and status in ('cancelled','pending','held'));
create policy "staff manage bookings" on bookings for all using (is_centre_staff(centre_id)) with check (is_centre_staff(centre_id));

-- KYC
create policy "own kyc" on kyc_documents for select using (profile_id = auth.uid() or is_hq() or has_role('finance'));
create policy "upload own kyc" on kyc_documents for insert with check (profile_id = auth.uid());
create policy "staff verify kyc" on kyc_documents for update using (is_hq() or has_role('finance'));

-- Agreements
create policy "staff read templates" on agreement_templates for select using (is_hq() or exists (select 1 from role_grants g where g.user_id = auth.uid() and g.role <> 'member'));
create policy "hq manages templates" on agreement_templates for all using (is_hq()) with check (is_hq());
create policy "party reads agreement" on agreements for select using (profile_id = auth.uid() or is_centre_staff(centre_id) or is_centre_partner(centre_id));
create policy "staff write agreements" on agreements for all using (is_centre_staff(centre_id)) with check (is_centre_staff(centre_id));

-- Billing
create policy "anyone reads billing rules" on billing_rules for select using (true);
create policy "hq edits billing rules" on billing_rules for update using (is_hq());
create policy "member reads own invoices" on invoices for select using (profile_id = auth.uid() or is_centre_staff(centre_id) or is_centre_partner(centre_id));
create policy "finance writes invoices" on invoices for all using (is_hq() or has_role('finance', centre_id)) with check (is_hq() or has_role('finance', centre_id));
create policy "lines follow invoice" on invoice_lines for select using (exists (select 1 from invoices i where i.id = invoice_id));
create policy "finance writes lines" on invoice_lines for all using (is_hq() or has_role('finance')) with check (is_hq() or has_role('finance'));
create policy "member reads own payments" on payments for select using (profile_id = auth.uid() or is_hq() or has_role('finance'));
create policy "staff record payments" on payments for insert with check (is_hq() or has_role('finance') or has_role('operator') or has_role('centre_manager'));
create policy "status log readable" on account_status_log for select using (profile_id = auth.uid() or is_hq() or has_role('finance'));

-- Requests and visitors
create policy "member reads own requests" on service_requests for select using (profile_id = auth.uid() or is_centre_staff(centre_id));
create policy "member raises request" on service_requests for insert with check (profile_id = auth.uid());
create policy "member rates own request" on service_requests for update using (profile_id = auth.uid() or is_centre_staff(centre_id));
create policy "host manages visitors" on visitors for all using (host_id = auth.uid() or is_centre_staff(centre_id)) with check (host_id = auth.uid() or is_centre_staff(centre_id));

-- Partner network
create policy "anyone applies as partner" on partners for insert with check (true);
create policy "partner reads self" on partners for select using (is_hq() or exists (
  select 1 from role_grants g where g.user_id = auth.uid() and g.partner_id = partners.id));
create policy "hq manages partners" on partners for update using (is_hq());
create policy "partner sites" on partner_sites for select using (is_hq() or exists (
  select 1 from role_grants g where g.user_id = auth.uid() and g.partner_id = partner_sites.partner_id));
create policy "hq manages sites" on partner_sites for all using (is_hq()) with check (is_hq());
create policy "partner reads payouts" on payouts for select using (is_hq() or has_role('finance') or exists (
  select 1 from role_grants g where g.user_id = auth.uid() and g.partner_id = payouts.partner_id));
create policy "finance writes payouts" on payouts for all using (is_hq() or has_role('finance')) with check (is_hq() or has_role('finance'));
create policy "partner reads referrals" on referrals for select using (is_hq() or exists (
  select 1 from role_grants g where g.user_id = auth.uid() and g.partner_id = referrals.partner_id));
create policy "hq manages referrals" on referrals for all using (is_hq()) with check (is_hq());

create policy "hq reads audit" on audit_log for select using (is_hq());

-- ---------------------------------------------------------------------------
-- Billing automation
-- ---------------------------------------------------------------------------

-- Keep invoice status in step with payments.
create or replace function apply_payment() returns trigger
language plpgsql security definer set search_path = public as $$
declare inv invoices;
begin
  if new.invoice_id is null then return new; end if;
  update invoices set amount_paid = amount_paid + new.amount where id = new.invoice_id returning * into inv;
  update invoices set status = case when inv.amount_paid >= inv.total then 'paid'::invoice_status
                                    else 'partially_paid'::invoice_status end
  where id = inv.id;
  -- Paying everything restores access immediately.
  if not exists (select 1 from invoices where profile_id = new.profile_id and status in ('issued','partially_paid','overdue') and due_date < current_date) then
    update profiles set account_status = 'active' where id = new.profile_id and account_status in ('restricted','blocked');
    if found then
      insert into account_status_log (profile_id, from_status, to_status, reason) values (new.profile_id, null, 'active', 'dues cleared');
    end if;
  end if;
  return new;
end $$;

create trigger payments_apply after insert on payments for each row execute function apply_payment();

-- Daily job: mark overdue invoices and restrict or block members per billing_rules.
create or replace function run_collections() returns void
language plpgsql security definer set search_path = public as $$
declare r billing_rules; m record;
begin
  select * into r from billing_rules where id = 1;

  update invoices set status = 'overdue'
  where status in ('issued','partially_paid') and due_date < current_date;

  for m in
    select p.id, p.account_status, max(current_date - i.due_date) as days_late
    from profiles p join invoices i on i.profile_id = p.id
    where i.status = 'overdue' and p.account_status in ('active','restricted')
    group by p.id, p.account_status
  loop
    if m.days_late >= r.block_after_days and m.account_status <> 'blocked' then
      update profiles set account_status = 'blocked' where id = m.id;
      insert into account_status_log (profile_id, from_status, to_status, reason)
      values (m.id, m.account_status, 'blocked', format('dues %s days late', m.days_late));
    elsif m.days_late >= r.restrict_after_days and m.account_status = 'active' then
      update profiles set account_status = 'restricted' where id = m.id;
      insert into account_status_log (profile_id, from_status, to_status, reason)
      values (m.id, 'active', 'restricted', format('dues %s days late', m.days_late));
    end if;
  end loop;

  -- Release booking holds that expired.
  update bookings set status = 'cancelled' where status = 'held' and hold_expires_at < now();
end $$;

-- ---------------------------------------------------------------------------
-- Live availability for the app (public, no personal data)
-- ---------------------------------------------------------------------------
create or replace view centre_occupancy with (security_invoker = false) as
select c.id as centre_id, c.name, c.city,
       count(s.*) filter (where st.unit = 'seat') as seats_total,
       coalesce(sum(s.capacity) filter (where st.unit = 'seat' and s.status = 'available'), 0) as seats_available,
       count(s.*) filter (where st.unit in ('room','hall')) as rooms_total
from centres c
join spaces s on s.centre_id = c.id
join space_types st on st.id = s.space_type_id
where c.is_published
group by c.id;

create or replace function busy_slots(p_space uuid, p_from timestamptz, p_to timestamptz)
returns table (starts_at timestamptz, ends_at timestamptz)
language sql stable security definer set search_path = public as $$
  select b.starts_at, b.ends_at from bookings b
  where b.space_id = p_space and b.status in ('held','confirmed')
    and tstzrange(b.starts_at, b.ends_at) && tstzrange(p_from, p_to)
  order by b.starts_at;
$$;
