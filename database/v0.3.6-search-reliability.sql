-- V0.3.6: backward-compatible search lifecycle, factual reconciliation, bounded recovery.
alter table public.job_search_runs add column last_activity_at timestamptz;
alter table public.job_search_runs add column recovered_at timestamptz;
alter table public.job_search_runs add column counts_finalized boolean not null default false;
-- Do not manufacture historical heartbeats. Use only recorded activity.
update public.job_search_runs r set last_activity_at=greatest(r.started_at,r.completed_at,
 (select max(v.imported_at) from public.vacancies v where v.import_run_id=r.run_id),
 (select max(s.checked_at) from public.source_search_checks s where s.run_id=r.run_id)),
 counts_finalized=r.status<>'running' and r.completed_at is not null
 and r.imported_count=(select count(*) from public.vacancies v where v.import_run_id=r.run_id)
 and r.discovered_count>=r.imported_count+r.duplicate_count+r.excluded_count+r.failed_count;
alter table public.job_search_runs alter column last_activity_at set not null;
alter table public.job_search_runs alter column last_activity_at set default now();
create unique index job_search_one_running_idx on public.job_search_runs(status) where status='running';
create index if not exists vacancies_import_run_idx on public.vacancies(import_run_id);

create function careerhub_private.guard_search_run() returns trigger language plpgsql security invoker set search_path='' as $$
declare actual integer; consistent boolean;
begin
 if tg_op='INSERT' then
  if new.status<>'running' or new.completed_at is not null or new.recovered_at is not null then raise exception 'New search batches must start running';end if;
  new.last_activity_at:=now();new.counts_finalized:=false;return new;
 end if;
 if new.run_id is distinct from old.run_id or new.started_at is distinct from old.started_at then raise exception 'Run identity is immutable';end if;
 if old.status<>'running' and new.status='running' then raise exception 'A closed search cannot reopen; start a new batch';end if;
 if old.recovered_at is not null then new.recovered_at:=old.recovered_at;end if;
 if new.status='running' then
  if new.completed_at is not null or new.recovered_at is not null then raise exception 'Running batch cannot have completion or recovery date';end if;
  new.last_activity_at:=now();new.counts_finalized:=false;return new;
 end if;
 if new.completed_at is null then new.completed_at:=now();end if;
 if old.status='running' then
  select count(*) into actual from public.vacancies v where v.import_run_id=new.run_id;
  consistent:=new.imported_count=actual and new.discovered_count>=actual+new.duplicate_count+new.excluded_count+new.failed_count;
  if not consistent then
   new.notes:=concat_ws(E'\n',nullif(new.notes,''),'Reconciled imported count from '||new.imported_count||' to '||actual||' persisted vacancies; original screening totals may be incomplete.');
   new.imported_count:=actual;
   if new.status='completed' then new.status:='partial';end if;
  end if;
  if new.status='completed' and new.failed_count>0 then new.status:='partial';end if;
  new.counts_finalized:=consistent and new.recovered_at is null;
  new.last_activity_at:=now();
 else
  -- Terminal records can receive note corrections, but never be reopened or have their audited counters changed.
  if (new.status,new.completed_at,new.discovered_count,new.duplicate_count,new.excluded_count,new.imported_count,new.failed_count,new.counts_finalized)
     is distinct from (old.status,old.completed_at,old.discovered_count,old.duplicate_count,old.excluded_count,old.imported_count,old.failed_count,old.counts_finalized)
  then raise exception 'Closed search totals are immutable';end if;
  new.last_activity_at:=old.last_activity_at;
 end if;
 return new;
end $$;
revoke all on function careerhub_private.guard_search_run() from public,anon,authenticated;
grant execute on function careerhub_private.guard_search_run() to service_role;
create trigger guard_search_run before insert or update on public.job_search_runs for each row execute function careerhub_private.guard_search_run();

-- Every persisted source check or vacancy import renews the lease. A row lock serializes finalization with writes.
create function careerhub_private.search_run_activity() returns trigger language plpgsql security invoker set search_path='' as $$
declare batch uuid;
begin
 if tg_table_name='vacancies' then batch:=new.import_run_id;else batch:=new.run_id;end if;
 if batch is null then return new;end if;
 update public.job_search_runs set last_activity_at=now() where run_id=batch and status='running';
 if not found then raise exception 'Cannot add activity to a closed search batch';end if;
 return new;
end $$;
revoke all on function careerhub_private.search_run_activity() from public,anon,authenticated;
grant execute on function careerhub_private.search_run_activity() to service_role;
create trigger vacancy_search_run_activity before insert on public.vacancies for each row execute function careerhub_private.search_run_activity();
create trigger source_search_run_activity before insert or update on public.source_search_checks for each row execute function careerhub_private.search_run_activity();

create function public.heartbeat_search_run(p_run uuid) returns boolean language plpgsql security invoker set search_path='' as $$
begin
 update public.job_search_runs set last_activity_at=now() where run_id=p_run and status='running';
 return found;
end $$;
revoke all on function public.heartbeat_search_run(uuid) from public,anon,authenticated;
grant execute on function public.heartbeat_search_run(uuid) to service_role;

-- Preserve existing batch alert IDs and semantics while distinguishing coverage from actual failures.
create or replace function careerhub_private.notify_search_run() returns trigger language plpgsql security invoker set search_path='' as $$
declare n bigint; alert_title text; alert_body text;
begin
 if new.status not in ('completed','partial','failed') or new.completed_at is null then return new;end if;
 select count(*) into n from public.vacancies where import_run_id=new.run_id;
 if n>0 then
  insert into public.notifications(kind,title,body,run_id,dedupe_key)
  values('new_vacancies','Ali AI — '||n||case when n=1 then ' new vacancy imported' else ' new vacancies imported' end,'Open this notification to view the imported vacancies.',new.run_id,'run:'||new.run_id::text||':vacancies') on conflict(dedupe_key) do nothing;
 end if;
 if new.status in ('partial','failed') or new.failed_count>0 or n<>new.imported_count or not new.counts_finalized then
  if new.recovered_at is not null then
   alert_title:='Ali AI — Interrupted search recovered';
   alert_body:='The inactive search was closed automatically. '||n||' committed vacancies were preserved. Unreported screening counts are incomplete.';
  elsif new.status='failed' or new.failed_count>0 or not new.counts_finalized or n<>new.imported_count then
   alert_title:='Ali AI — Search or import requires attention';
   alert_body:='Run status: '||new.status||'; reported failed imports: '||new.failed_count||'; linked vacancies: '||n||'. Check the search report for details.';
  else
   alert_title:='Ali AI — Partial search coverage';
   alert_body:='This batch finished with limited coverage or unverified leads, not necessarily a technical failure. '||n||' vacancies imported; review recorded limitations.';
  end if;
  insert into public.notifications(kind,title,body,run_id,dedupe_key)
  values('search_error',alert_title,alert_body,new.run_id,'run:'||new.run_id::text||':error') on conflict(dedupe_key) do nothing;
 end if;
 return new;
end $$;

create function careerhub_private.recover_stale_search_runs() returns integer language plpgsql security invoker set search_path='' as $$
declare r record; actual integer; checked integer; recovered integer:=0;
begin
 for r in select run_id from public.job_search_runs where status='running' and last_activity_at<now()-interval '2 hours' for update skip locked loop
  select count(*) into actual from public.vacancies where import_run_id=r.run_id;
  select count(*) into checked from public.source_search_checks where run_id=r.run_id;
  update public.job_search_runs set
   status=case when actual>0 or checked>0 then 'partial' else 'failed' end,
   completed_at=now(),recovered_at=now(),imported_count=actual,
   discovered_count=greatest(discovered_count,actual),
   notes=concat_ws(E'\n',nullif(notes,''),'Automatic recovery after 2 hours without recorded activity. Preserved '||actual||' committed vacancies and '||checked||' recorded source checks. Unreported screening totals are incomplete; no additional outcomes inferred.')
  where run_id=r.run_id and status='running' and last_activity_at<now()-interval '2 hours';
  if found then recovered:=recovered+1;end if;
 end loop;
 return recovered;
end $$;
revoke all on function careerhub_private.recover_stale_search_runs() from public,anon,authenticated,service_role;

-- Browser reads use existing owner-only policies via security-invoker view.
create view public.search_run_health with (security_invoker=true) as
select r.*,
 (select count(*)::integer from public.vacancies v where v.import_run_id=r.run_id) as actual_imports,
 (select count(*)::integer from public.source_search_checks s where s.run_id=r.run_id) as checks_total,
 (select count(*)::integer from public.source_search_checks s where s.run_id=r.run_id and s.outcome='success') as checks_success,
 (select count(distinct s.country_code)::integer from public.source_search_checks s where s.run_id=r.run_id) as checked_countries,
 case when r.counts_finalized then greatest(0,r.discovered_count-r.duplicate_count-r.excluded_count-r.imported_count-r.failed_count) else null end as unclassified_count
from public.job_search_runs r;
revoke all on public.search_run_health from public,anon,authenticated;
grant select on public.search_run_health to authenticated,service_role;
select cron.schedule('careerhub-search-recovery','*/5 * * * *',$$select careerhub_private.recover_stale_search_runs();$$);
