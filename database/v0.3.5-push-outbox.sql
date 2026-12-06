-- Automatic push outbox. No browser access to endpoints, dispatch credentials or delivery writes.
create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;
create table careerhub_private.push_dispatch_auth(singleton boolean primary key default true check(singleton),token text not null);
alter table careerhub_private.push_dispatch_auth enable row level security;
revoke all on careerhub_private.push_dispatch_auth from public,anon,authenticated;
grant select on careerhub_private.push_dispatch_auth to service_role;
insert into careerhub_private.push_dispatch_auth(token) values (replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-',''));
create table public.push_delivery_queue(
 notification_id uuid not null references public.notifications(notification_id) on delete cascade,
 device_id uuid not null references public.push_devices(device_id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','sending','accepted','failed','expired')),
 attempts integer not null default 0 check(attempts>=0),
 next_attempt_at timestamptz not null default now(),
 last_status integer,
 accepted_at timestamptz,
 primary key(notification_id,device_id)
);
create index push_delivery_due_idx on public.push_delivery_queue(next_attempt_at) where status in ('pending','sending');
alter table public.push_delivery_queue enable row level security;
revoke all on public.push_delivery_queue from public,anon,authenticated;
grant select,insert,update on public.push_delivery_queue to service_role;
create function careerhub_private.enqueue_notification_push() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if new.dedupe_key not like 'push-test:%' and new.dedupe_key not like 'manual-test:%' then
 insert into public.push_delivery_queue(notification_id,device_id)
 select new.notification_id,d.device_id from public.push_devices d
 on conflict do nothing;
 end if;
 return new;
end $$;
revoke all on function careerhub_private.enqueue_notification_push() from public,anon,authenticated;
grant execute on function careerhub_private.enqueue_notification_push() to service_role;
create trigger enqueue_notification_push after insert on public.notifications for each row execute function careerhub_private.enqueue_notification_push();
create function public.claim_push_deliveries(p_token text) returns table(notification_id uuid,device_id uuid,attempts integer,endpoint text,p256dh text,auth_secret text,kind text,dedupe_key text)
language plpgsql security invoker set search_path='' as $$
begin
 if p_token is null or not exists(select 1 from careerhub_private.push_dispatch_auth a where a.token=p_token) then raise exception 'Unauthorized' using errcode='42501';end if;
 update public.push_delivery_queue q set status='failed' where q.status in ('sending','pending') and q.attempts>=4 and q.next_attempt_at<=now();
 return query
 with take as (
 select q.notification_id,q.device_id from public.push_delivery_queue q
 where q.status in ('pending','sending') and q.next_attempt_at<=now() and q.attempts<4
 order by q.next_attempt_at,q.notification_id,q.device_id limit 10 for update skip locked
 ), claimed as (
 update public.push_delivery_queue q set status='sending',attempts=q.attempts+1,next_attempt_at=now()+interval '5 minutes'
 from take t where q.notification_id=t.notification_id and q.device_id=t.device_id
 returning q.notification_id,q.device_id,q.attempts
 )
 select c.notification_id,c.device_id,c.attempts,d.endpoint,d.p256dh,d.auth_secret,n.kind,n.dedupe_key
 from claimed c join public.push_devices d on d.device_id=c.device_id join public.notifications n on n.notification_id=c.notification_id;
end $$;
revoke all on function public.claim_push_deliveries(text) from public,anon,authenticated;
grant execute on function public.claim_push_deliveries(text) to service_role;
create function careerhub_private.dispatch_pending_push() returns bigint language plpgsql security invoker set search_path='' as $$
declare request_id bigint;
begin
 if not exists(select 1 from public.push_delivery_queue q where q.status in ('pending','sending') and q.next_attempt_at<=now()) then return null;end if;
 select net.http_post(url:='https://csvfdarcrivtswmcqqpb.supabase.co/functions/v1/careerhub-push-dispatch',headers:=jsonb_build_object('Content-Type','application/json','X-CareerHub-Dispatch',(select a.token from careerhub_private.push_dispatch_auth a where a.singleton)),body:='{}'::jsonb,timeout_milliseconds:=30000) into request_id;
 return request_id;
end $$;
revoke all on function careerhub_private.dispatch_pending_push() from public,anon,authenticated,service_role;
