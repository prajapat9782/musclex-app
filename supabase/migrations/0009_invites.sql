-- Invites: each athlete gets a short code. A new athlete who enters it within
-- 14 days of signing up follows the inviter (and vice versa), and both get 100 XP.

alter table public.profiles add column if not exists invite_code text unique
  check (invite_code ~ '^[A-Z2-9]{6}$');
alter table public.profiles add column if not exists invited_by uuid references public.profiles (id) on delete set null;

-- Only the functions below may set these two columns; the app can't edit them directly.
create or replace function public.guard_invite_columns() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      new.invite_code := null;
      new.invited_by := null;
    else
      new.invite_code := old.invite_code;
      new.invited_by := old.invited_by;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists profiles_guard_invite on public.profiles;
create trigger profiles_guard_invite before insert or update on public.profiles
  for each row execute function public.guard_invite_columns();

-- Your code (created on first call) and how many friends have joined with it.
create or replace function public.my_invite() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  code text;
  tries int := 0;
begin
  if uid is null then raise exception 'not signed in'; end if;
  select p.invite_code into code from public.profiles p where p.id = uid;
  while code is null loop
    tries := tries + 1;
    code := (select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '') from generate_series(1, 6));
    begin
      update public.profiles set invite_code = code where id = uid;
    exception when unique_violation then
      code := null;
      if tries > 10 then raise; end if;
    end;
  end loop;
  return jsonb_build_object(
    'code', code,
    'joined', (select count(*) from public.profiles p where p.invited_by = uid),
    'invited_by', (select i.name from public.profiles me join public.profiles i on i.id = me.invited_by where me.id = uid),
    'can_redeem', (select me.invited_by is null and u.created_at > now() - interval '14 days'
                   from public.profiles me join auth.users u on u.id = me.id where me.id = uid)
  );
end $$;
revoke all on function public.my_invite() from public, anon;
grant execute on function public.my_invite() to authenticated;

-- Enter a friend's code. Returns the friend's name.
create or replace function public.redeem_invite(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  inviter record;
begin
  if uid is null then raise exception 'not signed in'; end if;
  select p.id, p.name into inviter from public.profiles p where p.invite_code = upper(trim(p_code));
  if not found then raise exception 'That invite code doesn''t exist'; end if;
  if inviter.id = uid then raise exception 'That''s your own code'; end if;
  if exists (select 1 from public.profiles p where p.id = uid and p.invited_by is not null) then
    raise exception 'You''ve already used an invite code';
  end if;
  if not exists (select 1 from auth.users u where u.id = uid and u.created_at > now() - interval '14 days') then
    raise exception 'Invite codes can only be used in your first 14 days';
  end if;
  update public.profiles set invited_by = inviter.id where id = uid;
  insert into public.follows (follower_id, following_id) values (uid, inviter.id), (inviter.id, uid) on conflict do nothing;
  perform public.give_xp(uid, 'invite', inviter.id::text, 100);
  perform public.give_xp(inviter.id, 'invite', uid::text, 100);
  return inviter.name;
end $$;
revoke all on function public.redeem_invite(text) from public, anon;
grant execute on function public.redeem_invite(text) to authenticated;
