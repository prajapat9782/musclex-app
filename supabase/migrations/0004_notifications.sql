-- In-app notifications, created by the database when someone cheers your
-- post or follows you. Users can only read, mark read and delete their own.
-- (applied to the musculX project as migration "notifications_inbox")
create table if not exists public.notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  actor_id    uuid not null references public.profiles (id) on delete cascade,
  kind        text not null check (kind in ('cheer', 'follow')),
  post_id     uuid references public.posts (id) on delete cascade,
  created_at  timestamptz not null default now(),
  read_at     timestamptz,
  constraint notifications_once unique nulls not distinct (user_id, actor_id, kind, post_id)
);
create index if not exists notifications_user_created on public.notifications (user_id, created_at desc);
create index if not exists notifications_actor on public.notifications (actor_id);
create index if not exists notifications_post on public.notifications (post_id);
alter table public.notifications enable row level security;

create policy "notifications: read your own" on public.notifications for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "notifications: mark your own read" on public.notifications for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "notifications: delete your own" on public.notifications for delete to authenticated
  using ((select auth.uid()) = user_id);

grant select, delete on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

create or replace function public.notify_on_cheer() returns trigger
language plpgsql security definer set search_path = '' as $$
declare author uuid;
begin
  if tg_op = 'INSERT' then
    select p.user_id into author from public.posts p where p.id = new.post_id;
    if author is not null and author <> new.user_id then
      insert into public.notifications (user_id, actor_id, kind, post_id)
      values (author, new.user_id, 'cheer', new.post_id)
      on conflict on constraint notifications_once do nothing;
    end if;
    return new;
  end if;
  delete from public.notifications n
  where n.kind = 'cheer' and n.actor_id = old.user_id and n.post_id = old.post_id;
  return old;
end $$;

create or replace function public.notify_on_follow() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.notifications (user_id, actor_id, kind)
    values (new.following_id, new.follower_id, 'follow')
    on conflict on constraint notifications_once do nothing;
    return new;
  end if;
  delete from public.notifications n
  where n.kind = 'follow' and n.actor_id = old.follower_id and n.user_id = old.following_id;
  return old;
end $$;

revoke all on function public.notify_on_cheer() from public, anon, authenticated;
revoke all on function public.notify_on_follow() from public, anon, authenticated;

drop trigger if exists cheers_notify on public.cheers;
create trigger cheers_notify after insert or delete on public.cheers
  for each row execute function public.notify_on_cheer();
drop trigger if exists follows_notify on public.follows;
create trigger follows_notify after insert or delete on public.follows
  for each row execute function public.notify_on_follow();

create or replace function public.my_notifications(before timestamptz default now(), page_size int default 30)
returns table (id uuid, kind text, actor_id uuid, actor_name text, post_id uuid, post_title text,
               created_at timestamptz, read_at timestamptz, is_following_back boolean)
language sql stable security definer set search_path = '' as $$
  select n.id, n.kind, n.actor_id, coalesce(nullif(a.name, ''), 'Athlete'), n.post_id, p.title,
         n.created_at, n.read_at,
         exists (select 1 from public.follows f where f.follower_id = n.user_id and f.following_id = n.actor_id)
  from public.notifications n
  join public.profiles a on a.id = n.actor_id
  left join public.posts p on p.id = n.post_id
  where n.user_id = auth.uid() and n.created_at < before
  order by n.created_at desc
  limit least(greatest(page_size, 1), 100);
$$;
revoke all on function public.my_notifications(timestamptz, int) from public, anon;
grant execute on function public.my_notifications(timestamptz, int) to authenticated;
