-- Welcome for new athletes: when the profile is created (end of setup) they get
-- a "welcome" inbox notification. Its push goes out right away if a phone is
-- registered, otherwise when their first phone registers (within 2 days, if unread).
-- (No welcome email.)

alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in ('cheer', 'follow', 'welcome'));

create or replace function public.welcome_new_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, actor_id, kind) values (new.id, new.id, 'welcome')
  on conflict on constraint notifications_once do nothing;
  return new;
exception when others then
  -- Never block sign-up because of the welcome.
  return new;
end $$;
revoke all on function public.welcome_new_profile() from public, anon, authenticated;

drop trigger if exists profiles_welcome on public.profiles;
create trigger profiles_welcome after insert on public.profiles
  for each row execute function public.welcome_new_profile();

create or replace function public.register_device(p_token text, p_platform text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  first_device boolean;
  welcome uuid;
  secret text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if length(p_token) not between 20 and 4096 then raise exception 'bad token'; end if;
  first_device := not exists (select 1 from public.device_tokens t where t.user_id = auth.uid());
  insert into public.device_tokens (token, user_id, platform) values (p_token, auth.uid(), p_platform)
  on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();

  if first_device then
    select n.id into welcome from public.notifications n
    where n.user_id = auth.uid() and n.kind = 'welcome' and n.read_at is null and n.created_at > now() - interval '2 days';
    if welcome is not null then
      begin
        select s.decrypted_secret into secret from vault.decrypted_secrets s where s.name = 'push_webhook_secret';
        perform net.http_post(
          url := 'https://jetrqgmhlbhpieqoyyar.supabase.co/functions/v1/push',
          body := jsonb_build_object('notification_id', welcome),
          headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
          timeout_milliseconds := 5000
        );
      exception when others then null;
      end;
    end if;
  end if;
end $$;
revoke all on function public.register_device(text, text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;
