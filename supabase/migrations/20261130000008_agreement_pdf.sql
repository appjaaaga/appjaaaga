-- Staff upload the agreement PDF to the private "agreements" bucket; the sign function sends it to Leegality.
alter table agreements add column if not exists pdf_storage_path text;

insert into storage.buckets (id, name, public)
values ('agreements', 'agreements', false)
on conflict (id) do nothing;

create policy "staff manage agreement pdfs" on storage.objects for all
  using (bucket_id = 'agreements' and exists (select 1 from role_grants g where g.user_id = auth.uid() and g.role <> 'member'))
  with check (bucket_id = 'agreements' and exists (select 1 from role_grants g where g.user_id = auth.uid() and g.role <> 'member'));
