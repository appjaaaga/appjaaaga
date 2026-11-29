-- JAAAGA platform: core schema
-- Centres, spaces, members, bookings, agreements, billing, requests, partners.

create extension if not exists "pgcrypto";
create extension if not exists "btree_gist";

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type app_role as enum (
  'member', 'company_admin', 'operator', 'centre_manager', 'finance',
  'hq_admin', 'franchise_partner', 'investor', 'collaboration_partner'
);
create type ownership_model as enum ('owned', 'brand_franchise', 'direct_franchise', 'landlord_partnership');
create type space_kind as enum (
  'private_cabin', 'dedicated_desk', 'hot_desk', 'meeting_room',
  'conference_room', 'training_room', 'banquet_hall', 'virtual_office', 'other'
);
create type booking_unit as enum ('seat', 'room', 'hall', 'plan');
create type approval_mode as enum ('instant', 'approval');
create type inventory_status as enum ('available', 'held', 'booked', 'maintenance');
create type booking_status as enum ('pending', 'held', 'confirmed', 'cancelled', 'completed', 'no_show');
create type tour_status as enum ('requested', 'scheduled', 'done', 'cancelled', 'no_show');
create type lead_stage as enum ('enquiry', 'tour_booked', 'tour_done', 'quoted', 'won', 'lost');
create type agreement_status as enum ('draft', 'sent', 'signed', 'active', 'notice', 'ended', 'cancelled');
create type invoice_status as enum ('draft', 'issued', 'partially_paid', 'paid', 'overdue', 'void');
create type account_status as enum ('active', 'restricted', 'blocked', 'exited');
create type request_status as enum ('open', 'assigned', 'in_progress', 'resolved', 'closed');
create type partner_stage as enum ('enquiry', 'site_review', 'feasibility', 'term_sheet', 'agreement', 'fit_out', 'live', 'rejected');

-- ---------------------------------------------------------------------------
-- Organisation: owners, centres, profiles
-- ---------------------------------------------------------------------------
create table partners (
  id uuid primary key default gen_random_uuid(),
  kind ownership_model not null,
  name text not null,
  contact_name text,
  phone text,
  email text,
  pan text,
  gstin text,
  bank_account jsonb,             -- {name, number_last4, ifsc} ; full details kept in a vault, not here
  revenue_share_pct numeric(5,2), -- partner share of collected revenue
  royalty_pct numeric(5,2),       -- royalty paid to JAAAGA (brand franchise)
  minimum_guarantee numeric(12,2),
  stage partner_stage not null default 'enquiry',
  notes text,
  created_at timestamptz not null default now()
);

create table centres (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,      -- e.g. HYD-AMP
  name text not null,
  city text not null,
  address text not null,
  latitude double precision,
  longitude double precision,
  area_sqft integer,
  ownership ownership_model not null default 'owned',
  partner_id uuid references partners(id),
  amenities text[] not null default '{}',
  photos text[] not null default '{}',
  opening_hours jsonb not null default '{"mon_sat":"09:00-21:00","sun":"closed"}',
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table companies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  gstin text,
  pan text,
  billing_address text,
  created_at timestamptz not null default now()
);

-- One row per auth user.
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  email text,
  company_id uuid references companies(id),
  account_status account_status not null default 'active',
  lead_source text,
  marketing_consent boolean not null default false,
  created_at timestamptz not null default now()
);

-- Role grants, scoped to a centre (null centre = all centres).
create table role_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  role app_role not null,
  centre_id uuid references centres(id) on delete cascade,
  partner_id uuid references partners(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, role, centre_id)
);

-- ---------------------------------------------------------------------------
-- Inventory and pricing
-- ---------------------------------------------------------------------------
create table space_types (
  id uuid primary key default gen_random_uuid(),
  kind space_kind not null,
  label text not null,             -- shown in the app, editable by admin
  unit booking_unit not null,
  approval approval_mode not null default 'instant',
  min_block_minutes integer not null default 30,
  max_advance_days integer not null default 90,
  is_active boolean not null default true
);

create table spaces (
  id uuid primary key default gen_random_uuid(),
  centre_id uuid not null references centres(id) on delete cascade,
  space_type_id uuid not null references space_types(id),
  name text not null,              -- e.g. "Cabin C-07", "Board Room"
  floor text,
  capacity integer not null default 1,
  status inventory_status not null default 'available',
  photos text[] not null default '{}',
  features text[] not null default '{}',
  floor_plan_pos jsonb,            -- {x, y, w, h} on the centre floor plan
  is_bookable_online boolean not null default true,
  created_at timestamptz not null default now()
);

create table rate_cards (
  id uuid primary key default gen_random_uuid(),
  centre_id uuid references centres(id) on delete cascade,   -- null = default for all centres
  space_type_id uuid not null references space_types(id),
  period text not null check (period in ('hour', 'half_day', 'day', 'month', 'year', 'block_4h')),
  member_price numeric(12,2) not null,
  walkin_price numeric(12,2) not null,
  peak_multiplier numeric(4,2) not null default 1.0,
  gst_pct numeric(5,2) not null default 18.00,
  valid_from date not null default current_date,
  valid_to date
);

create table plans (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  space_type_id uuid references space_types(id),
  monthly_price numeric(12,2) not null,
  meeting_credits_hours integer not null default 0,
  printing_credits integer not null default 0,
  is_active boolean not null default true
);

create table coupons (
  code text primary key,
  pct_off numeric(5,2),
  amount_off numeric(12,2),
  valid_to date,
  max_uses integer,
  used integer not null default 0
);

-- ---------------------------------------------------------------------------
-- Leads, tours, quotes
-- ---------------------------------------------------------------------------
create table leads (
  id uuid primary key default gen_random_uuid(),
  centre_id uuid references centres(id),
  profile_id uuid references profiles(id),
  name text not null,
  phone text not null,
  email text,
  company text,
  team_size integer,
  budget_monthly numeric(12,2),
  interest space_kind,
  source text not null default 'website',
  stage lead_stage not null default 'enquiry',
  owner_id uuid references profiles(id),
  lost_reason text,
  created_at timestamptz not null default now()
);

create table tours (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references leads(id) on delete cascade,
  centre_id uuid not null references centres(id),
  scheduled_at timestamptz not null,
  status tour_status not null default 'scheduled',
  host_id uuid references profiles(id),
  notes text,
  created_at timestamptz not null default now()
);

create table quotes (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references leads(id) on delete cascade,
  centre_id uuid not null references centres(id),
  lines jsonb not null,            -- [{space_id, description, qty, unit_price}]
  term_months integer not null default 11,
  lock_in_months integer not null default 3,
  deposit_months numeric(4,1) not null default 2,
  escalation_pct numeric(5,2) not null default 5,
  monthly_total numeric(12,2) not null,
  valid_until date not null,
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Bookings (one engine for seats, rooms, halls)
-- ---------------------------------------------------------------------------
create table bookings (
  id uuid primary key default gen_random_uuid(),
  space_id uuid not null references spaces(id),
  centre_id uuid not null references centres(id),
  profile_id uuid not null references profiles(id),
  company_id uuid references companies(id),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  seats integer not null default 1,
  status booking_status not null default 'pending',
  hold_expires_at timestamptz,
  price numeric(12,2) not null default 0,
  credits_used_minutes integer not null default 0,
  addons jsonb not null default '[]',
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);

-- No two live bookings may overlap on a room or hall.
alter table bookings add constraint bookings_no_overlap
  exclude using gist (space_id with =, tstzrange(starts_at, ends_at) with &&)
  where (status in ('held', 'confirmed'));

create index bookings_centre_time on bookings (centre_id, starts_at);

-- ---------------------------------------------------------------------------
-- KYC, agreements
-- ---------------------------------------------------------------------------
create table kyc_documents (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid references profiles(id) on delete cascade,
  company_id uuid references companies(id) on delete cascade,
  doc_type text not null check (doc_type in ('pan', 'aadhaar', 'gst', 'coi', 'other')),
  storage_path text not null,
  verified_at timestamptz,
  verified_by uuid references profiles(id),
  created_at timestamptz not null default now()
);

create table agreement_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  body_markdown text not null,     -- with {{placeholders}}
  version integer not null default 1,
  is_active boolean not null default true
);

create table agreements (
  id uuid primary key default gen_random_uuid(),
  template_id uuid references agreement_templates(id),
  quote_id uuid references quotes(id),
  profile_id uuid not null references profiles(id),
  company_id uuid references companies(id),
  centre_id uuid not null references centres(id),
  space_ids uuid[] not null default '{}',
  monthly_fee numeric(12,2) not null,
  deposit numeric(12,2) not null default 0,
  start_date date not null,
  end_date date not null,
  lock_in_until date,
  escalation_pct numeric(5,2) not null default 5,
  notice_days integer not null default 30,
  status agreement_status not null default 'draft',
  esign_provider text,
  esign_ref text,
  signed_pdf_path text,
  signed_at timestamptz,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Billing
-- ---------------------------------------------------------------------------
create table billing_rules (
  id integer primary key default 1 check (id = 1),   -- single row
  invoice_day integer not null default 1,
  reminder_offsets_days integer[] not null default '{-3,0,3,7}',
  restrict_after_days integer not null default 7,
  block_after_days integer not null default 15,
  late_fee_pct numeric(5,2) not null default 0
);
insert into billing_rules default values;

create sequence invoice_seq;

create table invoices (
  id uuid primary key default gen_random_uuid(),
  number text unique not null default ('JAG/' || to_char(now(), 'YYYY') || '/' || lpad(nextval('invoice_seq')::text, 6, '0')),
  profile_id uuid not null references profiles(id),
  company_id uuid references companies(id),
  centre_id uuid not null references centres(id),
  agreement_id uuid references agreements(id),
  period_start date,
  period_end date,
  issue_date date not null default current_date,
  due_date date not null,
  subtotal numeric(12,2) not null,
  gst_amount numeric(12,2) not null,
  total numeric(12,2) not null,
  amount_paid numeric(12,2) not null default 0,
  status invoice_status not null default 'issued',
  pdf_path text,
  created_at timestamptz not null default now()
);

create table invoice_lines (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references invoices(id) on delete cascade,
  description text not null,
  sac_code text not null default '997212',
  qty numeric(10,2) not null default 1,
  unit_price numeric(12,2) not null,
  gst_pct numeric(5,2) not null default 18,
  booking_id uuid references bookings(id)
);

create table payments (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid references invoices(id),
  profile_id uuid not null references profiles(id),
  amount numeric(12,2) not null,
  method text not null check (method in ('upi', 'card', 'netbanking', 'bank_transfer', 'upi_autopay', 'enach', 'cash', 'cheque')),
  gateway text,
  gateway_ref text,
  received_at timestamptz not null default now(),
  recorded_by uuid references profiles(id)
);

create table account_status_log (
  id bigserial primary key,
  profile_id uuid not null references profiles(id),
  from_status account_status,
  to_status account_status not null,
  reason text not null,
  actor_id uuid references profiles(id),   -- null = system rule
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Member requests and visitors
-- ---------------------------------------------------------------------------
create table service_requests (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references profiles(id),
  centre_id uuid not null references centres(id),
  category text not null,           -- it, housekeeping, furniture, parking, id_card, extra_seat, other
  title text not null,
  details text,
  photo_path text,
  status request_status not null default 'open',
  assignee_id uuid references profiles(id),
  sla_due_at timestamptz,
  resolved_at timestamptz,
  rating smallint check (rating between 1 and 5),
  created_at timestamptz not null default now()
);

create table visitors (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references profiles(id),
  centre_id uuid not null references centres(id),
  name text not null,
  phone text,
  expected_at timestamptz not null,
  checked_in_at timestamptz,
  pass_code text not null default substr(md5(random()::text), 1, 6)
);

-- ---------------------------------------------------------------------------
-- Partner network
-- ---------------------------------------------------------------------------
create table partner_sites (
  id uuid primary key default gen_random_uuid(),
  partner_id uuid not null references partners(id) on delete cascade,
  address text not null,
  city text not null,
  area_sqft integer,
  floors integer,
  photos text[] not null default '{}',
  centre_id uuid references centres(id),   -- set once the site goes live
  stage partner_stage not null default 'enquiry',
  created_at timestamptz not null default now()
);

create table payouts (
  id uuid primary key default gen_random_uuid(),
  partner_id uuid not null references partners(id),
  centre_id uuid not null references centres(id),
  period_month date not null,               -- first day of month
  collected_revenue numeric(12,2) not null,
  agreed_costs numeric(12,2) not null default 0,
  partner_amount numeric(12,2) not null,
  jaaaga_amount numeric(12,2) not null,
  tds_amount numeric(12,2) not null default 0,
  status text not null default 'draft' check (status in ('draft', 'approved', 'paid')),
  statement_pdf_path text,
  unique (partner_id, centre_id, period_month)
);

create table referrals (
  id uuid primary key default gen_random_uuid(),
  partner_id uuid not null references partners(id),
  lead_id uuid not null references leads(id),
  commission_pct numeric(5,2) not null default 0,
  commission_amount numeric(12,2),
  paid_at timestamptz
);

-- ---------------------------------------------------------------------------
-- Audit
-- ---------------------------------------------------------------------------
create table audit_log (
  id bigserial primary key,
  actor_id uuid references profiles(id),
  action text not null,
  entity text not null,
  entity_id text,
  details jsonb,
  created_at timestamptz not null default now()
);
