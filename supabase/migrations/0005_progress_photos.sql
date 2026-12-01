-- Progress photos: private files in Storage, one folder per user ({user_id}/…).
-- (applied to the musculX project as migration "progress_photos")
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('progress-photos', 'progress-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy "progress photos: read your own" on storage.objects for select to authenticated
  using (bucket_id = 'progress-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "progress photos: upload to your folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'progress-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "progress photos: delete your own" on storage.objects for delete to authenticated
  using (bucket_id = 'progress-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create table if not exists public.progress_photos (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  taken_on    date not null default current_date,
  path        text not null unique,
  created_at  timestamptz not null default now(),
  check (split_part(path, '/', 1) = user_id::text)
);
create index if not exists progress_photos_user_taken on public.progress_photos (user_id, taken_on desc);
alter table public.progress_photos enable row level security;
create policy "progress_photos: owner all" on public.progress_photos for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
grant select, insert, delete on public.progress_photos to authenticated;
