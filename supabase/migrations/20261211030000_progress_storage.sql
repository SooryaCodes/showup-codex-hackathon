-- Private bucket for check-in and meal photos. Files live under <user id>/...
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('progress', 'progress', false, 15728640, array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do update set public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create or replace function private.can_view_progress(p_owner text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid()::text = p_owner
    or exists (
      select 1
      from public.crew_members mine
      join public.crew_members theirs on theirs.crew_id = mine.crew_id
      where mine.user_id = auth.uid()
        and theirs.user_id::text = p_owner
    );
$$;
revoke all on function private.can_view_progress(text) from public;
grant execute on function private.can_view_progress(text) to authenticated;

drop policy if exists "progress owner upload" on storage.objects;
create policy "progress owner upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'progress' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "progress owner update" on storage.objects;
create policy "progress owner update" on storage.objects for update to authenticated
  using (bucket_id = 'progress' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "progress owner delete" on storage.objects;
create policy "progress owner delete" on storage.objects for delete to authenticated
  using (bucket_id = 'progress' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "progress crew read" on storage.objects;
create policy "progress crew read" on storage.objects for select to authenticated
  using (bucket_id = 'progress' and private.can_view_progress((storage.foldername(name))[1]));
