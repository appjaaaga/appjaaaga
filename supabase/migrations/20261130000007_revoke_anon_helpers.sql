-- Security advisor fix: anonymous (logged-out) visitors must not call RLS helper functions.
-- Signed-in users keep EXECUTE because RLS policies run as the caller.
revoke execute on function public.has_role(public.app_role, uuid) from public, anon;
revoke execute on function public.is_centre_partner(uuid) from public, anon;
revoke execute on function public.is_centre_staff(uuid) from public, anon;
revoke execute on function public.is_hq() from public, anon;
