-- Weekly community challenges: three per week (Monday–Sunday, UTC), the same for everyone.
-- Join to appear on the challenge board; finishing one awards XP automatically.

create table if not exists public.challenge_entries (
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  week       date not null,
  challenge  text not null,
  joined_at  timestamptz not null default now(),
  primary key (user_id, week, challenge)
);
create index if not exists challenge_entries_week on public.challenge_entries (week, challenge);
alter table public.challenge_entries enable row level security;
create policy "challenge_entries: read own" on public.challenge_entries for select to authenticated
  using ((select auth.uid()) = user_id);
grant select on public.challenge_entries to authenticated;

create or replace function public.current_week() returns date
language sql stable set search_path = '' as $$
  select date_trunc('week', now() at time zone 'utc')::date;
$$;

-- The pool, and which three run in a given week.
create or replace function public.challenges_for(p_week date)
returns table (id text, title text, description text, target int, xp int)
language sql immutable set search_path = '' as $$
  select * from (values
    ('workouts4', 'Four-session week', 'Finish 4 workouts this week', 4, 150),
    ('sets60', 'Volume builder', 'Log 60 sets this week', 60, 150),
    ('tonnes20', '20 tonne club', 'Lift 20,000 kg in total this week', 20000, 200),
    ('active7', 'Seven for seven', 'Tick at least one habit every day this week', 7, 200),
    ('food5', 'Fuel tracker', 'Log food on 5 days this week', 5, 120),
    ('water5', 'Hydration week', 'Hit your water goal on 5 days', 5, 120),
    ('weigh3', 'Check-in week', 'Log your weight 3 times', 3, 100),
    ('cheer10', 'Hype squad', 'Cheer 10 posts this week', 10, 100)
  ) as p(id, title, description, target, xp)
  order by md5(p_week::text || p.id)
  limit 3;
$$;

-- One athlete's progress on a challenge in a week (internal).
create or replace function public.challenge_progress(p_uid uuid, p_week date, p_challenge text) returns int
language sql stable security definer set search_path = '' as $$
  with w as (select (p_week::timestamp at time zone 'utc') as t0, ((p_week + 7)::timestamp at time zone 'utc') as t1)
  select coalesce(case p_challenge
    when 'workouts4' then (select count(*) from public.workouts x, w where x.user_id = p_uid and x.ended_at is not null and x.started_at >= w.t0 and x.started_at < w.t1)
    when 'sets60' then (select count(*) from public.workout_sets x, w where x.user_id = p_uid and x.created_at >= w.t0 and x.created_at < w.t1)
    when 'tonnes20' then (select round(sum(x.weight_kg * x.reps)) from public.workout_sets x, w where x.user_id = p_uid and x.created_at >= w.t0 and x.created_at < w.t1)
    when 'active7' then (select count(distinct h.logged_on) from public.habit_logs h where h.user_id = p_uid and h.logged_on between p_week and p_week + 6)
    when 'food5' then (select count(distinct f.eaten_on) from public.food_entries f where f.user_id = p_uid and f.eaten_on between p_week and p_week + 6)
    when 'water5' then (select count(*) from public.water_logs wl join public.profiles pr on pr.id = wl.user_id
      where wl.user_id = p_uid and wl.logged_on between p_week and p_week + 6 and wl.ml >= greatest(1500, round(pr.weight_kg * 35 / 250) * 250))
    when 'weigh3' then (select count(*) from public.weight_logs x where x.user_id = p_uid and x.logged_on between p_week and p_week + 6)
    when 'cheer10' then (select count(*) from public.cheers c, w where c.user_id = p_uid and c.created_at >= w.t0 and c.created_at < w.t1)
  end, 0)::int;
$$;
revoke all on function public.challenge_progress(uuid, date, text) from public, anon, authenticated;

-- This week's challenges for the signed-in athlete. Also awards XP for any joined
-- challenge finished this week or last week (once each).
create or replace function public.week_challenges()
returns table (id text, title text, description text, target int, xp int, week date, ends_at timestamptz,
               joined boolean, progress int, participants int, completed boolean)
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  wk date := public.current_week();
  r record;
begin
  if uid is null then raise exception 'not signed in'; end if;
  for r in
    select e.week, e.challenge, c.target, c.xp from public.challenge_entries e
    cross join lateral public.challenges_for(e.week) c
    where e.user_id = uid and e.week in (wk, wk - 7) and c.id = e.challenge
  loop
    if public.challenge_progress(uid, r.week, r.challenge) >= r.target then
      perform public.give_xp(uid, 'challenge', r.week || ':' || r.challenge, r.xp);
    end if;
  end loop;

  return query
  select c.id, c.title, c.description, c.target, c.xp, wk,
         ((wk + 7)::timestamp at time zone 'utc'),
         exists (select 1 from public.challenge_entries e where e.user_id = uid and e.week = wk and e.challenge = c.id),
         least(c.target, public.challenge_progress(uid, wk, c.id)),
         (select count(*)::int from public.challenge_entries e where e.week = wk and e.challenge = c.id),
         public.challenge_progress(uid, wk, c.id) >= c.target
  from public.challenges_for(wk) c;
end $$;
revoke all on function public.week_challenges() from public, anon;
grant execute on function public.week_challenges() to authenticated;

create or replace function public.join_challenge(p_challenge text, p_join boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
declare wk date := public.current_week();
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.challenges_for(wk) c where c.id = p_challenge) then
    raise exception 'That challenge isn''t running this week';
  end if;
  if p_join then
    insert into public.challenge_entries (user_id, week, challenge) values (auth.uid(), wk, p_challenge) on conflict do nothing;
  else
    delete from public.challenge_entries where user_id = auth.uid() and week = wk and challenge = p_challenge;
  end if;
end $$;
revoke all on function public.join_challenge(text, boolean) from public, anon;
grant execute on function public.join_challenge(text, boolean) to authenticated;

-- Standings for one of this week's challenges: public athletes who joined, plus you.
create or replace function public.challenge_board(p_challenge text, lim int default 50)
returns table (rank int, user_id uuid, name text, country text, progress int, is_me boolean)
language sql stable security definer set search_path = '' as $$
  with wk as (select public.current_week() as w),
  rows as (
    select e.user_id, p.name, p.country, public.challenge_progress(e.user_id, wk.w, p_challenge) as progress, e.joined_at
    from public.challenge_entries e cross join wk
    join public.profiles p on p.id = e.user_id
    where e.week = wk.w and e.challenge = p_challenge and (p.is_public or e.user_id = auth.uid())
  ),
  ranked as (
    select (row_number() over (order by r.progress desc, r.joined_at))::int as rank, r.* from rows r
  )
  select k.rank, k.user_id, k.name, k.country, k.progress, k.user_id = auth.uid()
  from ranked k
  where k.rank <= greatest(1, least(lim, 100)) or k.user_id = auth.uid()
  order by k.rank;
$$;
revoke all on function public.challenge_board(text, int) from public, anon;
grant execute on function public.challenge_board(text, int) to authenticated;
