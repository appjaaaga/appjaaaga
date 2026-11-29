-- Run RLS as the caller, not the view owner. Anonymous readers still see
-- published centres and their spaces through the existing public read policies.
alter view centre_occupancy set (security_invoker = true);
