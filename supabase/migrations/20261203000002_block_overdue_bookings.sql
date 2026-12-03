-- Members with an invoice more than block_after_days past due cannot book.
-- Grace period is set to 3 days (agreed in the project thread).
update billing_rules set block_after_days = 3 where id = 1;

-- Member booking with invoice ("pay by invoice").
-- A member books a space; the booking is confirmed and an invoice is issued
-- that the member pays later. Members cannot write invoices directly, so this
-- function runs with definer rights and checks the caller itself.

create or replace function create_booking_invoice(
  p_space uuid,
  p_starts timestamptz,
  p_ends timestamptz
) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_space spaces%rowtype;
  v_kind text;
  v_rate rate_cards%rowtype;
  v_hours integer;
  v_units numeric;
  v_subtotal numeric(12,2);
  v_gst numeric(12,2);
  v_booking_id uuid;
  v_invoice_id uuid;
  v_invoice_number text;
begin
  if v_uid is null then
    raise exception 'Please sign in first';
  end if;
  if (select account_status from profiles where id = v_uid) <> 'active' then
    raise exception 'Clear your dues to make new bookings';
  end if;
  -- Block new bookings as soon as any invoice is past the grace period,
  -- even before the daily collections job has changed the account status.
  if exists (
    select 1 from invoices i
    cross join billing_rules r
    where i.profile_id = v_uid
      and i.status in ('issued', 'partially_paid', 'overdue')
      and i.due_date < current_date - r.block_after_days
  ) then
    raise exception 'Clear your dues to make new bookings';
  end if;
  if p_ends <= p_starts then
    raise exception 'The booking end time must be after the start time';
  end if;

  select * into v_space from spaces where id = p_space;
  if not found or not v_space.is_bookable_online or v_space.status <> 'available' then
    raise exception 'This space is not available to book online';
  end if;

  select st.kind into v_kind from space_types st where st.id = v_space.space_type_id;

  -- Day passes are priced per day, everything else per hour.
  select * into v_rate
  from rate_cards rc
  where rc.space_type_id = v_space.space_type_id
    and rc.period = case when v_kind = 'hot_desk' then 'day' else 'hour' end
    and (rc.centre_id = v_space.centre_id or rc.centre_id is null)
    and rc.valid_from <= current_date
    and (rc.valid_to is null or rc.valid_to >= current_date)
  order by rc.centre_id nulls last, rc.valid_from desc
  limit 1;
  if not found then
    raise exception 'Price is not set for this space. Please contact the centre.';
  end if;

  if v_kind = 'hot_desk' then
    v_units := 1;
  else
    v_hours := ceil(extract(epoch from (p_ends - p_starts)) / 3600.0);
    v_units := greatest(v_hours, 1);
  end if;

  v_subtotal := round(v_rate.member_price * v_units, 2);
  v_gst := round(v_subtotal * v_rate.gst_pct / 100, 2);

  insert into bookings (space_id, centre_id, profile_id, starts_at, ends_at, status, price)
  values (p_space, v_space.centre_id, v_uid, p_starts, p_ends, 'confirmed', v_subtotal)
  returning id into v_booking_id;

  insert into invoices (profile_id, centre_id, period_start, period_end, due_date, subtotal, gst_amount, total, status)
  values (
    v_uid,
    v_space.centre_id,
    p_starts::date,
    p_ends::date,
    current_date + 7,
    v_subtotal,
    v_gst,
    v_subtotal + v_gst,
    'issued'
  )
  returning id, number into v_invoice_id, v_invoice_number;

  insert into invoice_lines (invoice_id, description, unit_price, qty, gst_pct, booking_id)
  values (
    v_invoice_id,
    'Booking: ' || v_space.name || ' (' || to_char(p_starts at time zone 'Asia/Kolkata', 'DD Mon YYYY HH24:MI') || ')',
    v_rate.member_price,
    v_units,
    v_rate.gst_pct,
    v_booking_id
  );

  return v_invoice_number;
end;
$$;

revoke all on function create_booking_invoice(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function create_booking_invoice(uuid, timestamptz, timestamptz) to authenticated;
