-- Applied to the musculX project as migrations "fix_touch_updated_at_search_path",
-- "grant_build2_tables" and "optimize_build1_policies".

alter function public.touch_updated_at() set search_path = '';

-- New tables are not granted to API roles automatically in this project.
-- Grant only what each table needs; Row Level Security still limits rows.
grant select on public.exercises to authenticated;
grant select, insert, update, delete on public.workouts to authenticated;
grant select, insert, update, delete on public.workout_sets to authenticated;
grant select, insert, delete on public.follows to authenticated;
grant select, insert, delete on public.posts to authenticated;
grant select, insert, delete on public.cheers to authenticated;

-- The app never reads profiles while signed out.
revoke all on public.profiles from anon;

-- Same rules as 0001; (select auth.uid()) is evaluated once per query, not per row.
drop policy if exists "profiles: owner can read" on public.profiles;
drop policy if exists "profiles: owner can insert" on public.profiles;
drop policy if exists "profiles: owner can update" on public.profiles;
create policy "profiles: owner can read" on public.profiles for select to authenticated using ((select auth.uid()) = id);
create policy "profiles: owner can insert" on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
create policy "profiles: owner can update" on public.profiles for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

drop policy if exists "food_entries: owner all" on public.food_entries;
create policy "food_entries: owner all" on public.food_entries for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "saved_meals: owner all" on public.saved_meals;
create policy "saved_meals: owner all" on public.saved_meals for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "water_logs: owner all" on public.water_logs;
create policy "water_logs: owner all" on public.water_logs for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "habit_logs: owner all" on public.habit_logs;
create policy "habit_logs: owner all" on public.habit_logs for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "weight_logs: owner all" on public.weight_logs;
create policy "weight_logs: owner all" on public.weight_logs for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Build-1 tables (already granted on musculX; listed so a fresh project matches).
grant select, insert, update, delete on public.profiles, public.food_entries, public.saved_meals,
  public.water_logs, public.habit_logs, public.weight_logs to authenticated;
