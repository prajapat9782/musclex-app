-- ===========================================================================
-- MuscleX build 2: live workouts, exercise library, community
-- (applied to the musculX project as migration "workouts_and_community")
-- ===========================================================================

-- Body stats are private: other users read athletes only through the
-- functions below, which return name, goal and streak, never weight or age.
drop policy if exists "profiles: public can read" on public.profiles;

-- ---------------------------------------------------------------------------
-- Exercise library (shared catalogue, read-only for users)
-- ---------------------------------------------------------------------------
create table if not exists public.exercises (
  id            text primary key,
  name          text not null,
  muscle_group  text not null check (muscle_group in ('Chest','Back','Legs','Shoulders','Arms','Core')),
  equipment     text not null,
  level         text not null check (level in ('Beginner','Intermediate','Advanced')),
  muscles       text[] not null default '{}',
  steps         text[] not null default '{}'
);
alter table public.exercises enable row level security;
create policy "exercises: signed-in users can read" on public.exercises for select to authenticated using (true);

-- ---------------------------------------------------------------------------
-- Workouts and their sets
-- ---------------------------------------------------------------------------
create table if not exists public.workouts (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title         text not null,
  started_at    timestamptz not null default now(),
  ended_at      timestamptz,
  duration_s    int  check (duration_s >= 0),
  volume_kg     numeric(9,1) not null default 0 check (volume_kg >= 0),
  sets_done     int  not null default 0 check (sets_done >= 0),
  created_at    timestamptz not null default now()
);
create index if not exists workouts_user_started on public.workouts (user_id, started_at desc);
alter table public.workouts enable row level security;
create policy "workouts: owner all" on public.workouts for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create table if not exists public.workout_sets (
  id            uuid primary key default gen_random_uuid(),
  workout_id    uuid not null references public.workouts (id) on delete cascade,
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  exercise_id   text not null references public.exercises (id),
  set_index     int  not null check (set_index >= 0),
  weight_kg     numeric(6,2) not null default 0 check (weight_kg >= 0),
  reps          int  not null default 0 check (reps >= 0),
  created_at    timestamptz not null default now()
);
create index if not exists workout_sets_workout on public.workout_sets (workout_id);
create index if not exists workout_sets_user_ex on public.workout_sets (user_id, exercise_id);
alter table public.workout_sets enable row level security;
create policy "workout_sets: owner all" on public.workout_sets for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id and exists (select 1 from public.workouts w where w.id = workout_id and w.user_id = (select auth.uid())));

-- ---------------------------------------------------------------------------
-- Community: follows, posts, cheers
-- ---------------------------------------------------------------------------
create table if not exists public.follows (
  follower_id   uuid not null references public.profiles (id) on delete cascade,
  following_id  uuid not null references public.profiles (id) on delete cascade,
  created_at    timestamptz not null default now(),
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);
create index if not exists follows_following on public.follows (following_id);
alter table public.follows enable row level security;
create policy "follows: see your own" on public.follows for select to authenticated
  using ((select auth.uid()) in (follower_id, following_id));
create policy "follows: follow as yourself" on public.follows for insert to authenticated
  with check ((select auth.uid()) = follower_id);
create policy "follows: unfollow as yourself" on public.follows for delete to authenticated
  using ((select auth.uid()) = follower_id);

create table if not exists public.posts (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  workout_id    uuid references public.workouts (id) on delete set null,
  title         text not null check (char_length(title) between 1 and 120),
  body          text not null default '' check (char_length(body) <= 500),
  stats         jsonb not null default '[]'::jsonb,
  created_at    timestamptz not null default now()
);
create index if not exists posts_created on public.posts (created_at desc);
create index if not exists posts_user on public.posts (user_id, created_at desc);
alter table public.posts enable row level security;
create policy "posts: read your own" on public.posts for select to authenticated using ((select auth.uid()) = user_id);
create policy "posts: write your own" on public.posts for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "posts: delete your own" on public.posts for delete to authenticated using ((select auth.uid()) = user_id);

create table if not exists public.cheers (
  post_id       uuid not null references public.posts (id) on delete cascade,
  user_id       uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  created_at    timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index if not exists cheers_user on public.cheers (user_id);
alter table public.cheers enable row level security;
create policy "cheers: see your own" on public.cheers for select to authenticated using ((select auth.uid()) = user_id);
create policy "cheers: cheer as yourself" on public.cheers for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "cheers: remove your own" on public.cheers for delete to authenticated using ((select auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- Streak: consecutive days with at least one habit ticked, ending today or
-- yesterday. Internal helper: not callable by users directly.
-- ---------------------------------------------------------------------------
create or replace function public.streak_of(uid uuid) returns int
language sql stable security definer set search_path = '' as $$
  with days as (
    select distinct logged_on as d from public.habit_logs where user_id = uid and logged_on <= current_date
  ), anchor as (
    select case when exists (select 1 from days where d = current_date) then current_date else current_date - 1 end as s
  ), ranked as (
    select (select s from anchor) - d as off, row_number() over (order by d desc) - 1 as rn
    from days where d <= (select s from anchor)
  )
  select count(*)::int from ranked where off = rn;
$$;
revoke all on function public.streak_of(uuid) from public, anon, authenticated;

-- Feed of public posts ('all') or of people you follow plus yourself ('following').
create or replace function public.community_feed(scope text default 'all', before timestamptz default now(), page_size int default 20)
returns table (id uuid, user_id uuid, author_name text, author_goal text, streak int, title text, body text, stats jsonb,
               created_at timestamptz, cheers int, cheered boolean, is_mine boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.user_id, coalesce(nullif(pr.name, ''), 'Athlete'), pr.goal, public.streak_of(p.user_id),
         p.title, p.body, p.stats, p.created_at,
         (select count(*)::int from public.cheers c where c.post_id = p.id),
         exists (select 1 from public.cheers c where c.post_id = p.id and c.user_id = auth.uid()),
         p.user_id = auth.uid()
  from public.posts p
  join public.profiles pr on pr.id = p.user_id
  where auth.uid() is not null
    and (pr.is_public or p.user_id = auth.uid())
    and p.created_at < before
    and (scope <> 'following' or p.user_id = auth.uid()
         or exists (select 1 from public.follows f where f.follower_id = auth.uid() and f.following_id = p.user_id))
  order by p.created_at desc
  limit least(greatest(page_size, 1), 50);
$$;

-- Top public streaks.
create or replace function public.top_streaks(n int default 10)
returns table (user_id uuid, name text, streak int)
language sql stable security definer set search_path = '' as $$
  select * from (
    select pr.id, coalesce(nullif(pr.name, ''), 'Athlete'), public.streak_of(pr.id) as s
    from public.profiles pr where pr.is_public and auth.uid() is not null
  ) t where t.s > 0 order by t.s desc limit least(greatest(n, 1), 50);
$$;

-- Search public athletes by name.
create or replace function public.search_athletes(q text)
returns table (user_id uuid, name text, goal text, streak int, is_following boolean)
language sql stable security definer set search_path = '' as $$
  select pr.id, coalesce(nullif(pr.name, ''), 'Athlete'), pr.goal, public.streak_of(pr.id),
         exists (select 1 from public.follows f where f.follower_id = auth.uid() and f.following_id = pr.id)
  from public.profiles pr
  where auth.uid() is not null and pr.is_public and pr.id <> auth.uid()
    and char_length(trim(q)) >= 2 and pr.name ilike '%' || replace(replace(trim(q), '%', ''), '_', '') || '%'
  order by pr.name limit 20;
$$;

-- An athlete's public journey (null if the profile is private and not yours).
create or replace function public.athlete_profile(uid uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else (
    select jsonb_build_object(
      'id', pr.id,
      'name', coalesce(nullif(pr.name, ''), 'Athlete'),
      'goal', pr.goal, 'level', pr.level, 'days_per_week', pr.days_per_week,
      'streak', public.streak_of(pr.id),
      'followers', (select count(*) from public.follows f where f.following_id = pr.id),
      'following', (select count(*) from public.follows f where f.follower_id = pr.id),
      'workouts', (select count(*) from public.workouts w where w.user_id = pr.id and w.ended_at is not null),
      'is_following', exists (select 1 from public.follows f where f.follower_id = auth.uid() and f.following_id = pr.id),
      'is_me', pr.id = auth.uid(),
      'records', coalesce((
        select jsonb_agg(r order by r->>'weight_kg' desc) from (
          select jsonb_build_object('exercise', e.name, 'weight_kg', max(s.weight_kg)) as r
          from public.workout_sets s join public.exercises e on e.id = s.exercise_id
          where s.user_id = pr.id and s.weight_kg > 0
          group by e.name order by max(s.weight_kg) desc limit 3
        ) x), '[]'::jsonb),
      'active_days', coalesce((
        select jsonb_agg(d order by d) from (
          select distinct logged_on as d from public.habit_logs h where h.user_id = pr.id and logged_on > current_date - 84
        ) y), '[]'::jsonb)
    ) from public.profiles pr where pr.id = uid and (pr.is_public or pr.id = auth.uid())
  ) end;
$$;

revoke all on function public.community_feed(text, timestamptz, int) from public, anon;
revoke all on function public.top_streaks(int) from public, anon;
revoke all on function public.search_athletes(text) from public, anon;
revoke all on function public.athlete_profile(uuid) from public, anon;
grant execute on function public.community_feed(text, timestamptz, int) to authenticated;
grant execute on function public.top_streaks(int) to authenticated;
grant execute on function public.search_athletes(text) to authenticated;
grant execute on function public.athlete_profile(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Starter exercise catalogue
-- ---------------------------------------------------------------------------
insert into public.exercises (id, name, muscle_group, equipment, level, muscles, steps) values
('bench','Bench press','Chest','Barbell','Intermediate','{Chest,"Front delts",Triceps}','{"Lie back, eyes under the bar, feet flat.","Lower the bar to mid-chest with elbows about 45°.","Press up and slightly back to lockout."}'),
('incline_db','Incline dumbbell press','Chest','Dumbbell','Intermediate','{"Upper chest","Front delts",Triceps}','{"Set the bench to about 30°.","Lower the dumbbells to the sides of your chest.","Press up until arms are straight."}'),
('cable_fly','Cable chest fly','Chest','Cable','Beginner','{Chest,"Front delts"}','{"Set pulleys at shoulder height and step forward.","With soft elbows, sweep hands together in an arc.","Return slowly until you feel a chest stretch."}'),
('pushup','Push-up','Chest','Bodyweight','Beginner','{Chest,Triceps,Core}','{"Hands under shoulders, body in a straight line.","Lower until your chest nearly touches the floor.","Push back up without letting hips sag."}'),
('row','Barbell row','Back','Barbell','Intermediate','{Lats,"Upper back",Biceps}','{"Hinge to about 45° with a flat back.","Pull the bar to your lower ribs.","Lower under control."}'),
('pulldown','Lat pulldown','Back','Cable','Beginner','{Lats,Biceps}','{"Grip slightly wider than shoulders.","Pull the bar to your upper chest, chest up.","Let it rise slowly to a full stretch."}'),
('pullup','Pull-up','Back','Bodyweight','Intermediate','{Lats,Biceps,"Upper back"}','{"Hang with hands just wider than shoulders.","Pull until your chin passes the bar.","Lower all the way down."}'),
('seated_row','Seated cable row','Back','Cable','Beginner','{"Mid back",Lats,Biceps}','{"Sit tall, feet braced.","Pull the handle to your stomach, squeezing shoulder blades.","Return slowly with a straight back."}'),
('deadlift','Deadlift','Back','Barbell','Advanced','{Hamstrings,Glutes,"Lower back"}','{"Bar over mid-foot, hips back, flat back.","Drive through the floor and stand tall.","Lower by pushing hips back first."}'),
('squat','Back squat','Legs','Barbell','Intermediate','{Quads,Glutes,Core}','{"Bar on upper back, feet shoulder-width.","Sit down and back until thighs are at least parallel.","Drive up through mid-foot."}'),
('rdl','Romanian deadlift','Legs','Barbell','Intermediate','{Hamstrings,Glutes,"Lower back"}','{"Stand tall with soft knees.","Push hips back, sliding the bar down your thighs.","Squeeze glutes to stand back up."}'),
('leg_press','Leg press','Legs','Machine','Beginner','{Quads,Glutes}','{"Feet shoulder-width on the platform.","Lower until knees reach about 90°.","Press back up without locking knees."}'),
('lunge','Walking lunge','Legs','Dumbbell','Beginner','{Quads,Glutes,Hamstrings}','{"Step forward and lower the back knee towards the floor.","Push through the front heel.","Alternate legs as you walk."}'),
('leg_curl','Lying leg curl','Legs','Machine','Beginner','{Hamstrings}','{"Pad just above your heels.","Curl your heels towards your glutes.","Lower slowly."}'),
('calf_raise','Standing calf raise','Legs','Machine','Beginner','{Calves}','{"Balls of feet on the edge.","Rise as high as you can.","Lower into a deep stretch."}'),
('ohp','Overhead press','Shoulders','Barbell','Intermediate','{"Front delts",Triceps,"Upper chest"}','{"Bar on front shoulders, glutes tight.","Press straight up, moving your head back.","Lock out overhead, then lower."}'),
('lateral','Lateral raise','Shoulders','Dumbbell','Beginner','{"Side delts"}','{"Dumbbells at sides, slight lean forward.","Raise out to shoulder height, elbows soft.","Lower slowly — don’t swing."}'),
('face_pull','Face pull','Shoulders','Cable','Beginner','{"Rear delts","Upper back"}','{"Rope at face height.","Pull towards your face, elbows high.","Return with control."}'),
('curl','Dumbbell curl','Arms','Dumbbell','Beginner','{Biceps,Forearms}','{"Elbows pinned at your sides.","Curl up while turning palms to face you.","Lower all the way down."}'),
('hammer_curl','Hammer curl','Arms','Dumbbell','Beginner','{Biceps,Forearms}','{"Palms facing each other.","Curl up keeping wrists neutral.","Lower slowly."}'),
('pushdown','Triceps pushdown','Arms','Cable','Beginner','{Triceps}','{"Elbows tucked, slight forward lean.","Push down until arms are straight.","Let the handle rise to elbow height."}'),
('skull_crusher','Skull crusher','Arms','Barbell','Intermediate','{Triceps}','{"Lie back holding an EZ bar above your chest.","Bend elbows to lower the bar towards your forehead.","Extend back up."}'),
('plank','Plank','Core','Bodyweight','Beginner','{Abs,Obliques,"Lower back"}','{"Forearms under shoulders.","Brace abs and squeeze glutes, body straight.","Hold and breathe steadily."}'),
('hanging_raise','Hanging leg raise','Core','Bodyweight','Intermediate','{Abs,"Hip flexors"}','{"Hang from a bar.","Raise legs until thighs pass parallel.","Lower without swinging."}')
on conflict (id) do nothing;
