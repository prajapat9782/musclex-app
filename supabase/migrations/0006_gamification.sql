-- ===========================================================================
-- MuscleX build: strength ranks, XP and levels, daily quests, medals,
-- leaderboards. Everything is computed in the database so scores can't be
-- edited from the app. (applied to musculX as migration "gamification")
-- ===========================================================================

-- Country, for country leaderboards (ISO 3166 alpha-2, e.g. 'IN').
alter table public.profiles add column if not exists country text check (country is null or country ~ '^[A-Z]{2}$');

-- ---------------------------------------------------------------------------
-- Strength standards: the estimated one-rep max (or reps, for bodyweight
-- moves) that scores 1000. Weight standards are multiples of bodyweight; for
-- dumbbell moves the weight logged is one dumbbell.
-- ---------------------------------------------------------------------------
alter table public.exercises add column if not exists scoring text check (scoring in ('weight', 'reps'));
alter table public.exercises add column if not exists elite_m numeric(5,2);
alter table public.exercises add column if not exists elite_f numeric(5,2);

update public.exercises e set scoring = v.scoring, elite_m = v.m, elite_f = v.f
from (values
  ('bench','weight',2.0,1.3), ('incline_db','weight',0.7,0.45), ('cable_fly','weight',0.6,0.4), ('pushup','reps',60,40),
  ('row','weight',1.8,1.2), ('pulldown','weight',1.5,1.0), ('pullup','reps',25,15), ('seated_row','weight',1.6,1.1),
  ('deadlift','weight',3.0,2.3), ('squat','weight',2.5,1.9), ('rdl','weight',2.2,1.6), ('leg_press','weight',5.0,3.8),
  ('lunge','weight',0.6,0.45), ('leg_curl','weight',1.2,0.8), ('calf_raise','weight',2.5,2.0), ('ohp','weight',1.3,0.85),
  ('lateral','weight',0.35,0.22), ('face_pull','weight',0.8,0.5), ('curl','weight',0.55,0.35), ('hammer_curl','weight',0.6,0.38),
  ('pushdown','weight',1.0,0.65), ('skull_crusher','weight',1.0,0.65), ('hanging_raise','reps',25,18)
) as v(id, scoring, m, f)
where e.id = v.id;

-- Score 1–1000 for one set. Weight moves: Epley estimated 1RM (reps capped at
-- 15) as a multiple of bodyweight, against the standard, on a 1.5 power curve
-- so early progress isn't inflated. Reps moves: reps against the standard.
create or replace function public.lift_score(p_exercise text, p_weight numeric, p_reps int, p_sex text, p_bw numeric)
returns int language sql stable set search_path = '' as $$
  select case
    when e.scoring = 'weight' and p_weight > 0 and p_reps > 0 and p_bw > 0 then
      least(1000, greatest(1, round(1000 * power(least(1.0,
        (p_weight * (1 + case when p_reps <= 1 then 0 else least(p_reps, 15) / 30.0 end)) / p_bw
        / (case when p_sex = 'female' then e.elite_f else e.elite_m end)), 1.5))))::int
    when e.scoring = 'reps' and p_reps > 0 then
      least(1000, greatest(1, round(1000 * power(least(1.0, p_reps::numeric / (case when p_sex = 'female' then e.elite_f else e.elite_m end)), 1.2))))::int
  end
  from public.exercises e where e.id = p_exercise;
$$;

-- Best score per user per exercise, kept up to date by a trigger.
create table if not exists public.lift_scores (
  user_id        uuid not null references auth.users (id) on delete cascade,
  exercise_id    text not null references public.exercises (id),
  best_score     int  not null check (best_score between 1 and 1000),
  best_weight_kg numeric(6,2) not null default 0,
  best_reps      int  not null default 0,
  achieved_at    timestamptz not null default now(),
  primary key (user_id, exercise_id)
);
alter table public.lift_scores enable row level security;
create policy "lift_scores: read your own" on public.lift_scores for select to authenticated using ((select auth.uid()) = user_id);
grant select on public.lift_scores to authenticated;

-- ---------------------------------------------------------------------------
-- XP ledger. One row per reward; the unique key stops double rewards.
-- ---------------------------------------------------------------------------
create table if not exists public.xp_events (
  user_id     uuid not null references auth.users (id) on delete cascade,
  source      text not null,
  ref         text not null,
  amount      int  not null check (amount > 0),
  created_at  timestamptz not null default now(),
  primary key (user_id, source, ref)
);
create index if not exists xp_events_user_created on public.xp_events (user_id, created_at desc);
alter table public.xp_events enable row level security;
create policy "xp_events: read your own" on public.xp_events for select to authenticated using ((select auth.uid()) = user_id);
grant select on public.xp_events to authenticated;

create or replace function public.give_xp(uid uuid, src text, r text, amt int) returns void
language sql security definer set search_path = '' as $$
  insert into public.xp_events (user_id, source, ref, amount) values (uid, src, r, amt) on conflict do nothing;
$$;
revoke all on function public.give_xp(uuid, text, text, int) from public, anon, authenticated;

create or replace function public.take_xp(uid uuid, src text, r text) returns void
language sql security definer set search_path = '' as $$
  delete from public.xp_events where user_id = uid and source = src and ref = r;
$$;
revoke all on function public.take_xp(uuid, text, text) from public, anon, authenticated;

-- Sets: +5 XP each; better scores update lift_scores (+25 XP for a new best, once per lift per day).
create or replace function public.on_set_logged() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  sx text; bw numeric; s int; prev int;
begin
  perform public.give_xp(new.user_id, 'set', new.id::text, 5);
  select p.sex, p.weight_kg into sx, bw from public.profiles p where p.id = new.user_id;
  s := public.lift_score(new.exercise_id, new.weight_kg, new.reps, coalesce(sx, 'male'), coalesce(bw, 72));
  if s is null then return new; end if;
  select l.best_score into prev from public.lift_scores l where l.user_id = new.user_id and l.exercise_id = new.exercise_id;
  if prev is null or s > prev then
    insert into public.lift_scores (user_id, exercise_id, best_score, best_weight_kg, best_reps, achieved_at)
    values (new.user_id, new.exercise_id, s, new.weight_kg, new.reps, now())
    on conflict (user_id, exercise_id) do update
      set best_score = excluded.best_score, best_weight_kg = excluded.best_weight_kg,
          best_reps = excluded.best_reps, achieved_at = excluded.achieved_at;
    if prev is not null then
      perform public.give_xp(new.user_id, 'pr', new.exercise_id || ':' || current_date, 25);
    end if;
  end if;
  return new;
end $$;

create or replace function public.on_workout_logged() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.ended_at is not null then perform public.give_xp(new.user_id, 'workout', new.id::text, 100); end if;
  return new;
end $$;

create or replace function public.on_habit_changed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform public.give_xp(new.user_id, 'habit', new.logged_on || ':' || new.habit, 10);
    return new;
  end if;
  perform public.take_xp(old.user_id, 'habit', old.logged_on || ':' || old.habit);
  return old;
end $$;

create or replace function public.on_food_logged() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.give_xp(new.user_id, 'meal', new.eaten_on || ':' || new.slot, 5);
  return new;
end $$;

create or replace function public.on_water_logged() returns trigger
language plpgsql security definer set search_path = '' as $$
declare bw numeric;
begin
  select p.weight_kg into bw from public.profiles p where p.id = new.user_id;
  if new.ml >= greatest(1500, round(coalesce(bw, 72) * 35 / 250) * 250) then
    perform public.give_xp(new.user_id, 'water', new.logged_on::text, 20);
  end if;
  return new;
end $$;

create or replace function public.on_weight_logged() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.give_xp(new.user_id, 'weigh_in', new.logged_on::text, 10);
  return new;
end $$;

create or replace function public.on_post_changed() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform public.give_xp(new.user_id, 'post', new.id::text, 10);
    return new;
  end if;
  perform public.take_xp(old.user_id, 'post', old.id::text);
  return old;
end $$;

revoke all on function public.on_set_logged() from public, anon, authenticated;
revoke all on function public.on_workout_logged() from public, anon, authenticated;
revoke all on function public.on_habit_changed() from public, anon, authenticated;
revoke all on function public.on_food_logged() from public, anon, authenticated;
revoke all on function public.on_water_logged() from public, anon, authenticated;
revoke all on function public.on_weight_logged() from public, anon, authenticated;
revoke all on function public.on_post_changed() from public, anon, authenticated;

drop trigger if exists sets_xp on public.workout_sets;
create trigger sets_xp after insert on public.workout_sets for each row execute function public.on_set_logged();
drop trigger if exists workouts_xp on public.workouts;
create trigger workouts_xp after insert on public.workouts for each row execute function public.on_workout_logged();
drop trigger if exists habits_xp on public.habit_logs;
create trigger habits_xp after insert or delete on public.habit_logs for each row execute function public.on_habit_changed();
drop trigger if exists food_xp on public.food_entries;
create trigger food_xp after insert on public.food_entries for each row execute function public.on_food_logged();
drop trigger if exists water_xp on public.water_logs;
create trigger water_xp after insert or update on public.water_logs for each row execute function public.on_water_logged();
drop trigger if exists weight_xp on public.weight_logs;
create trigger weight_xp after insert on public.weight_logs for each row execute function public.on_weight_logged();
drop trigger if exists posts_xp on public.posts;
create trigger posts_xp after insert or delete on public.posts for each row execute function public.on_post_changed();

-- Overall strength: average of a user's five best lift scores. Internal.
create or replace function public.overall_score(uid uuid) returns int
language sql stable security definer set search_path = '' as $$
  select round(avg(best_score))::int from (
    select best_score from public.lift_scores where user_id = uid order by best_score desc limit 5
  ) t;
$$;
revoke all on function public.overall_score(uuid) from public, anon, authenticated;

-- Your total XP and strength (runs with your own permissions).
create or replace function public.my_stats() returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'xp', (select coalesce(sum(amount), 0) from public.xp_events where user_id = auth.uid()),
    'xp_today', (select coalesce(sum(amount), 0) from public.xp_events where user_id = auth.uid() and created_at > now() - interval '24 hours'),
    'overall', (select round(avg(best_score))::int from (select best_score from public.lift_scores where user_id = auth.uid() order by best_score desc limit 5) t)
  );
$$;
revoke all on function public.my_stats() from public, anon;
grant execute on function public.my_stats() to authenticated;

-- ---------------------------------------------------------------------------
-- Daily quests: three per person per day, picked from a pool, checked
-- against real data. p_day is the user's local date, p_tz their time zone.
-- ---------------------------------------------------------------------------
create or replace function public.my_quests(p_day date, p_tz text)
returns table (id text, title text, target int, progress int, xp int, claimed boolean)
language sql stable set search_path = '' as $$
  with me as (select auth.uid() as uid),
  pool (id, title, target, xp) as (values
    ('workout', 'Finish a workout', 1, 60),
    ('sets15', 'Log 15 sets', 15, 50),
    ('meals3', 'Log 3 meals', 3, 40),
    ('water', 'Hit your water goal', 1, 40),
    ('habits3', 'Tick 3 habits', 3, 40),
    ('weigh', 'Log your weight', 1, 30),
    ('cheer', 'Cheer an athlete', 1, 30),
    ('post', 'Share an update', 1, 30)
  ),
  picked as (
    select p.* from pool p, me order by md5(me.uid::text || p_day::text || p.id) limit 3
  ),
  counts as (
    select
      (select count(*) from public.workouts w, me where w.user_id = me.uid and w.ended_at is not null and (w.started_at at time zone p_tz)::date = p_day) as workout,
      (select count(*) from public.workout_sets s, me where s.user_id = me.uid and (s.created_at at time zone p_tz)::date = p_day) as sets15,
      (select count(distinct f.slot) from public.food_entries f, me where f.user_id = me.uid and f.eaten_on = p_day) as meals3,
      (select count(*) from public.water_logs wl, public.profiles pr, me
        where wl.user_id = me.uid and pr.id = me.uid and wl.logged_on = p_day
          and wl.ml >= greatest(1500, round(pr.weight_kg * 35 / 250) * 250)) as water,
      (select count(*) from public.habit_logs h, me where h.user_id = me.uid and h.logged_on = p_day) as habits3,
      (select count(*) from public.weight_logs x, me where x.user_id = me.uid and x.logged_on = p_day) as weigh,
      (select count(*) from public.cheers c, me where c.user_id = me.uid and (c.created_at at time zone p_tz)::date = p_day) as cheer,
      (select count(*) from public.posts po, me where po.user_id = me.uid and (po.created_at at time zone p_tz)::date = p_day) as post
  )
  select q.id, q.title, q.target,
         least(q.target, case q.id
           when 'workout' then c.workout when 'sets15' then c.sets15 when 'meals3' then c.meals3
           when 'water' then c.water when 'habits3' then c.habits3 when 'weigh' then c.weigh
           when 'cheer' then c.cheer else c.post end)::int,
         q.xp,
         exists (select 1 from public.xp_events x, me where x.user_id = me.uid and x.source = 'quest' and x.ref = p_day || ':' || q.id)
  from picked q, counts c
  order by q.id;
$$;
revoke all on function public.my_quests(date, text) from public, anon;
grant execute on function public.my_quests(date, text) to authenticated;

create or replace function public.claim_quest(p_day date, p_tz text, p_quest text) returns int
language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if abs(p_day - (now() at time zone p_tz)::date) > 0 then raise exception 'You can only claim today''s quests'; end if;
  select * into q from public.my_quests(p_day, p_tz) t where t.id = p_quest;
  if not found then raise exception 'That quest isn''t one of today''s'; end if;
  if q.progress < q.target then raise exception 'Quest not complete yet'; end if;
  perform public.give_xp(auth.uid(), 'quest', p_day || ':' || p_quest, q.xp);
  return q.xp;
end $$;
revoke all on function public.claim_quest(date, text, text) from public, anon;
grant execute on function public.claim_quest(date, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Medals: checked on demand, stored once earned (+100 XP each).
-- ---------------------------------------------------------------------------
create table if not exists public.medals_earned (
  user_id    uuid not null references auth.users (id) on delete cascade,
  medal      text not null,
  earned_at  timestamptz not null default now(),
  primary key (user_id, medal)
);
alter table public.medals_earned enable row level security;
create policy "medals: read your own" on public.medals_earned for select to authenticated using ((select auth.uid()) = user_id);
grant select on public.medals_earned to authenticated;

create or replace function public.check_medals()
returns table (id text, title text, description text, goal int, progress int, earned_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  v_workouts int; v_streak int; v_best int; v_volume int; v_food int; v_followers int; v_xp int;
begin
  if uid is null then raise exception 'not signed in'; end if;
  select count(*) into v_workouts from public.workouts w where w.user_id = uid and w.ended_at is not null;
  v_streak := public.streak_of(uid);
  select coalesce(max(best_score), 0) into v_best from public.lift_scores l where l.user_id = uid;
  select coalesce(sum(w.volume_kg), 0)::int into v_volume from public.workouts w where w.user_id = uid;
  select count(distinct f.eaten_on) into v_food from public.food_entries f where f.user_id = uid;
  select count(*) into v_followers from public.follows f where f.following_id = uid;
  select coalesce(sum(x.amount), 0) into v_xp from public.xp_events x where x.user_id = uid;

  create temporary table if not exists _medals (id text, title text, description text, metric text, goal int) on commit drop;
  truncate _medals;
  insert into _medals values
    ('first_workout', 'First rep', 'Finish your first workout', 'workouts', 1),
    ('workouts_10', 'Regular', 'Finish 10 workouts', 'workouts', 10),
    ('workouts_50', 'Committed', 'Finish 50 workouts', 'workouts', 50),
    ('workouts_100', 'Centurion', 'Finish 100 workouts', 'workouts', 100),
    ('streak_7', 'On fire', 'Reach a 7-day streak', 'streak', 7),
    ('streak_30', 'Unbreakable', 'Reach a 30-day streak', 'streak', 30),
    ('streak_100', 'Hundred days', 'Reach a 100-day streak', 'streak', 100),
    ('gold_lift', 'Gold standard', 'Reach Gold on any lift', 'best', 400),
    ('diamond_lift', 'Diamond', 'Reach Diamond on any lift', 'best', 700),
    ('volume_10t', 'Ten tonnes', 'Lift 10,000 kg in total', 'volume', 10000),
    ('volume_100t', 'Hundred tonnes', 'Lift 100,000 kg in total', 'volume', 100000),
    ('food_7', 'Fuel week', 'Log food on 7 different days', 'food', 7),
    ('followers_5', 'Crew', 'Get 5 followers', 'followers', 5),
    ('level_10', 'Level 10', 'Reach level 10', 'xp', 4500);

  -- Award anything newly reached.
  with reached as (
    select m.id from _medals m
    where case m.metric when 'workouts' then v_workouts when 'streak' then v_streak when 'best' then v_best
            when 'volume' then v_volume when 'food' then v_food when 'followers' then v_followers else v_xp end >= m.goal
  ), fresh as (
    insert into public.medals_earned (user_id, medal) select uid, r.id from reached r
    on conflict do nothing returning medal
  )
  insert into public.xp_events (user_id, source, ref, amount) select uid, 'medal', f.medal, 100 from fresh f on conflict do nothing;

  return query
    select m.id, m.title, m.description, m.goal,
      least(m.goal, case m.metric when 'workouts' then v_workouts when 'streak' then v_streak when 'best' then v_best
            when 'volume' then v_volume when 'food' then v_food when 'followers' then v_followers else v_xp end)::int,
      e.earned_at
    from _medals m left join public.medals_earned e on e.user_id = uid and e.medal = m.id
    order by e.earned_at nulls last, m.goal;
end $$;
revoke all on function public.check_medals() from public, anon;
grant execute on function public.check_medals() to authenticated;

-- ---------------------------------------------------------------------------
-- Leaderboards: metric 'strength' (overall, or one lift), 'xp' or 'streak';
-- scope 'friends' (you + people you follow), 'country' or 'world'.
-- Public profiles only, plus you. Returns the top rows and always your row.
-- ---------------------------------------------------------------------------
create or replace function public.leaderboard(metric text, scope text, exercise text default null, lim int default 50)
returns table (rank int, user_id uuid, name text, country text, value int, is_me boolean)
language sql stable security definer set search_path = '' as $$
  with me as (select p.id, p.country from public.profiles p where p.id = auth.uid()),
  pool as (
    select p.id, coalesce(nullif(p.name, ''), 'Athlete') as name, p.country
    from public.profiles p, me
    where (p.is_public or p.id = me.id)
      and (scope = 'world'
        or (scope = 'country' and p.country is not null and p.country = me.country)
        or (scope = 'friends' and (p.id = me.id or exists (select 1 from public.follows f where f.follower_id = me.id and f.following_id = p.id))))
  ),
  scored as (
    select pool.id, pool.name, pool.country,
      (case metric
        when 'xp' then (select coalesce(sum(x.amount), 0) from public.xp_events x where x.user_id = pool.id)
        when 'streak' then public.streak_of(pool.id)
        when 'strength' then
          case when exercise is null then public.overall_score(pool.id)
               else (select l.best_score from public.lift_scores l where l.user_id = pool.id and l.exercise_id = exercise) end
      end)::int as value
    from pool
  ),
  ranked as (select rank() over (order by s.value desc)::int as rnk, s.* from scored s where s.value > 0)
  select r.rnk, r.id, r.name, r.country, r.value, r.id = auth.uid()
  from ranked r
  where r.rnk <= least(greatest(lim, 1), 100) or r.id = auth.uid()
  order by r.rnk, r.name;
$$;
revoke all on function public.leaderboard(text, text, text, int) from public, anon;
grant execute on function public.leaderboard(text, text, text, int) to authenticated;

-- Athlete profile now also shows level XP and overall strength.
create or replace function public.athlete_profile(uid uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else (
    select jsonb_build_object(
      'id', pr.id,
      'name', coalesce(nullif(pr.name, ''), 'Athlete'),
      'goal', pr.goal, 'level', pr.level, 'days_per_week', pr.days_per_week, 'country', pr.country,
      'streak', public.streak_of(pr.id),
      'xp', (select coalesce(sum(x.amount), 0) from public.xp_events x where x.user_id = pr.id),
      'overall', public.overall_score(pr.id),
      'followers', (select count(*) from public.follows f where f.following_id = pr.id),
      'following', (select count(*) from public.follows f where f.follower_id = pr.id),
      'workouts', (select count(*) from public.workouts w where w.user_id = pr.id and w.ended_at is not null),
      'is_following', exists (select 1 from public.follows f where f.follower_id = auth.uid() and f.following_id = pr.id),
      'is_me', pr.id = auth.uid(),
      'records', coalesce((
        select jsonb_agg(r order by (r->>'score')::int desc) from (
          select jsonb_build_object('exercise', e.name, 'weight_kg', l.best_weight_kg, 'reps', l.best_reps, 'score', l.best_score) as r
          from public.lift_scores l join public.exercises e on e.id = l.exercise_id
          where l.user_id = pr.id order by l.best_score desc limit 3
        ) x), '[]'::jsonb),
      'active_days', coalesce((
        select jsonb_agg(d order by d) from (
          select distinct logged_on as d from public.habit_logs h where h.user_id = pr.id and logged_on > current_date - 84
        ) y), '[]'::jsonb)
    ) from public.profiles pr where pr.id = uid and (pr.is_public or pr.id = auth.uid())
  ) end;
$$;
