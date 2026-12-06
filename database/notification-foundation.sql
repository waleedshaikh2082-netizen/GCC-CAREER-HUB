-- Notification foundation: private in-app history and real import-batch links.
alter table public.vacancies add column import_run_id uuid references public.job_search_runs(run_id);
create index vacancies_import_run_idx on public.vacancies(import_run_id) where import_run_id is not null;
create table public.notifications (
 notification_id uuid primary key default gen_random_uuid(),
 kind text not null check(kind in ('new_vacancies','search_error','system','reminder','briefing')),
 title text not null check(length(btrim(title))>0),
 body text,
 run_id uuid references public.job_search_runs(run_id),
 dedupe_key text not null unique,
 created_at timestamptz not null default now(),
 read_at timestamptz
);
create index notifications_recent_idx on public.notifications(created_at desc,notification_id desc);
create index notifications_unread_idx on public.notifications(created_at desc) where read_at is null;
alter table public.notifications enable row level security;
revoke all on public.notifications from public,anon,authenticated;
grant select on public.notifications to authenticated;
grant update(read_at) on public.notifications to authenticated;
grant select,insert,update on public.notifications to service_role;
create policy owner_read_notifications on public.notifications for select to authenticated using ((select public.has_workspace_access()));
create policy owner_mark_notifications on public.notifications for update to authenticated using ((select public.has_workspace_access())) with check ((select public.has_workspace_access()));
create function careerhub_private.notify_search_run() returns trigger
language plpgsql security invoker set search_path='' as $$
declare n bigint;
begin
 if new.status not in ('completed','partial','failed') or new.completed_at is null then return new; end if;
 select count(*) into n from public.vacancies where import_run_id=new.run_id;
 if n>0 then
   insert into public.notifications(kind,title,body,run_id,dedupe_key)
   values('new_vacancies','Ali AI — '||n||case when n=1 then ' new vacancy imported' else ' new vacancies imported' end,'Open this notification to view the imported vacancies.',new.run_id,'run:'||new.run_id::text||':vacancies')
   on conflict(dedupe_key) do nothing;
 end if;
 if new.status in ('partial','failed') or new.failed_count>0 or n<>new.imported_count then
   insert into public.notifications(kind,title,body,run_id,dedupe_key)
   values('search_error','Ali AI — search or import requires attention','The run reported '||new.status||', '||new.failed_count||' failed imports and '||n||' linked vacancies.',new.run_id,'run:'||new.run_id::text||':error')
   on conflict(dedupe_key) do nothing;
 end if;
 return new;
end; $$;
revoke all on function careerhub_private.notify_search_run() from public,anon,authenticated;
grant execute on function careerhub_private.notify_search_run() to service_role;
create trigger notify_search_run after insert or update on public.job_search_runs for each row execute function careerhub_private.notify_search_run();
