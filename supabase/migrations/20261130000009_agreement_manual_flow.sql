-- Manual agreement process: staff verify KYC, email the agreement, hand over a hard copy.
-- Leegality e-sign is paused; esign columns stay for later use.
alter table agreements
  add column if not exists email_sent_at timestamptz,
  add column if not exists hard_copy_given_at timestamptz,
  add column if not exists annexure_paths text[] not null default '{}';
