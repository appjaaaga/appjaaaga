-- Triggers and the daily job are not API endpoints. RLS helpers and busy_slots stay callable.
revoke execute on function apply_payment() from public, anon, authenticated;
revoke execute on function handle_new_user() from public, anon, authenticated;
revoke execute on function run_collections() from public, anon, authenticated;
revoke execute on function rls_auto_enable() from public, anon, authenticated;

create schema if not exists extensions;
alter extension btree_gist set schema extensions;
