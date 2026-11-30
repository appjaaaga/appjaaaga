-- Online payments arrive from Cashfree without a card or UPI breakdown.
alter table payments drop constraint payments_method_check;
alter table payments add constraint payments_method_check check (method in
  ('upi','card','netbanking','bank_transfer','upi_autopay','enach','cash','cheque','online'));

-- One row per gateway event, so a repeated webhook cannot record the same money twice.
create unique index payments_gateway_ref_key on payments (gateway, gateway_ref) where gateway_ref is not null;
