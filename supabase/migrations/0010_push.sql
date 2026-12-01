-- Push notifications through Firebase Cloud Messaging.
-- The app registers each device's FCM token; every new inbox notification
-- calls the `push` Edge Function, which sends it to that athlete's devices.

create extension if not exists pg_net with schema extensions;

create table if not exists public.device_tokens (
  token       text primary key,
  user_id     uuid not null references auth.users (id) on delete cascade,
  platform    text not null check (platform in ('android', 'ios', 'web')),
  updated_at  timestamptz not null default now()
);
create index if not exists device_tokens_user on public.device_tokens (user_id);
alter table public.device_tokens enable row level security;
create policy "device_tokens: read own" on public.device_tokens for select to authenticated using ((select auth.uid()) = user_id);
grant select on public.device_tokens to authenticated;

-- A token belongs to whoever is signed in on that device now.
create or replace function public.register_device(p_token text, p_platform text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if length(p_token) not between 20 and 4096 then raise exception 'bad token'; end if;
  insert into public.device_tokens (token, user_id, platform) values (p_token, auth.uid(), p_platform)
  on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
end $$;
revoke all on function public.register_device(text, text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;

create or replace function public.unregister_device(p_token text) returns void
language sql security definer set search_path = '' as $$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$$;
revoke all on function public.unregister_device(text) from public, anon;
grant execute on function public.unregister_device(text) to authenticated;

-- Shared secret between the database trigger and the Edge Function, kept in Vault.
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'push_webhook_secret') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'push_webhook_secret', 'Signs calls from the notifications trigger to the push Edge Function');
  end if;
end $$;

-- Only the Edge Function (service role) can check the secret.
create or replace function public.verify_push_secret(p_secret text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from vault.decrypted_secrets s where s.name = 'push_webhook_secret' and s.decrypted_secret = p_secret);
$$;
revoke all on function public.verify_push_secret(text) from public, anon, authenticated;
grant execute on function public.verify_push_secret(text) to service_role;

create or replace function public.notify_push() returns trigger
language plpgsql security definer set search_path = '' as $$
declare secret text;
begin
  if not exists (select 1 from public.device_tokens t where t.user_id = new.user_id) then return new; end if;
  select s.decrypted_secret into secret from vault.decrypted_secrets s where s.name = 'push_webhook_secret';
  perform net.http_post(
    url := 'https://jetrqgmhlbhpieqoyyar.supabase.co/functions/v1/push',
    body := jsonb_build_object('notification_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  -- A failed push must never block the cheer or follow itself.
  return new;
end $$;

drop trigger if exists notifications_push on public.notifications;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.notify_push();
