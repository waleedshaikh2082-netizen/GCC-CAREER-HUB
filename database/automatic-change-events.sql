-- Event-driven delivery after a committed notification. Existing cron remains fallback.
create function careerhub_private.wake_push_dispatch() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 begin
  perform careerhub_private.dispatch_pending_push();
 exception when others then
  -- Outbox survives transport failure; scheduled dispatch retries.
  raise warning 'Push dispatch wakeup failed; durable outbox retained';
 end;
 return null;
end $$;
revoke all on function careerhub_private.wake_push_dispatch() from public,anon,authenticated,service_role;
create trigger wake_push_dispatch after insert on public.notifications for each statement execute function careerhub_private.wake_push_dispatch();

-- Automatic commit events, shared by signed GitHub workflow and polling fallback.
create function public.record_careerhub_commit(p_sha text,p_subject text) returns boolean
language plpgsql security invoker set search_path='' as $$
declare n integer;
begin
 if p_sha is null or p_sha !~ '^[a-f0-9]{40}$' then raise exception 'Invalid commit SHA';end if;
 insert into public.notifications(kind,title,body,dedupe_key)
 values('system','Ali AI — Website code changed',left(coalesce(nullif(trim(p_subject),''),'A new main-branch commit was recorded.'),240)||' (commit '||left(p_sha,8)||'). Publication is tracked separately.','release:commit:'||p_sha)
 on conflict(dedupe_key) do nothing;
 get diagnostics n=row_count;return n=1;
end $$;
revoke all on function public.record_careerhub_commit(text,text) from public,anon,authenticated;
grant execute on function public.record_careerhub_commit(text,text) to service_role;

create table careerhub_private.commit_watch (
 singleton boolean primary key default true check(singleton),
 last_sha text not null check(last_sha ~ '^[a-f0-9]{40}$'),
 request_id bigint,
 requested_at timestamptz,
 next_poll_at timestamptz not null default now(),
 last_checked_at timestamptz,
 last_error text,
 page integer not null default 1 check(page>0),
 scan_head text,
 scan_anchor text
);
alter table careerhub_private.commit_watch enable row level security;
revoke all on careerhub_private.commit_watch from public,anon,authenticated,service_role;
insert into careerhub_private.commit_watch(last_sha) values('d7be9a75755f9928dbed69899a4db046988246d9');
create table careerhub_private.commit_scan (
 sha text primary key check(sha ~ '^[a-f0-9]{40}$'),
 subject text,
 page integer not null,
 position bigint not null
);
alter table careerhub_private.commit_scan enable row level security;
revoke all on careerhub_private.commit_scan from public,anon,authenticated,service_role;

create function careerhub_private.poll_github_commits() returns void
language plpgsql security invoker set search_path='' as $$
declare w careerhub_private.commit_watch%rowtype; r record; e record; rows jsonb; req bigint; anchor_found boolean:=false; anchor text; head text; page_n integer; item_sha text;
begin
 select * into w from careerhub_private.commit_watch where singleton for update;
 if w.request_id is not null then
  select status_code,content,timed_out,error_msg into r from net._http_response where id=w.request_id;
  if not found and w.requested_at>now()-interval '2 minutes' then return;end if;
  if not found or r.status_code is distinct from 200 or coalesce(r.timed_out,false) or r.error_msg is not null then
   update careerhub_private.commit_watch set request_id=null,last_error='GitHub commit check failed or rate limited',next_poll_at=now()+interval '10 minutes' where singleton;
   return;
  end if;
  begin rows:=r.content::jsonb;exception when others then rows:=null;end;
  if jsonb_typeof(rows) is distinct from 'array' then update careerhub_private.commit_watch set request_id=null,last_error='Invalid GitHub response',next_poll_at=now()+interval '10 minutes' where singleton;return;end if;
  if w.page=1 then
   head:=rows->0->>'sha';anchor:=w.last_sha;
   if head is null or head !~ '^[a-f0-9]{40}$' then update careerhub_private.commit_watch set request_id=null,last_error='Invalid GitHub head',next_poll_at=now()+interval '10 minutes' where singleton;return;end if;
  else head:=w.scan_head;anchor:=w.scan_anchor;end if;
  for e in select value,ordinality from jsonb_array_elements(rows) with ordinality loop
   item_sha:=e.value->>'sha';
   if item_sha=anchor then anchor_found:=true;exit;end if;
   if item_sha ~ '^[a-f0-9]{40}$' then
    insert into careerhub_private.commit_scan(sha,subject,page,position) values(item_sha,left(split_part(e.value->'commit'->>'message',chr(10),1),240),w.page,e.ordinality) on conflict(sha) do nothing;
   end if;
  end loop;
  if anchor_found then
   for e in select sha,subject from careerhub_private.commit_scan order by page desc,position desc loop
    perform public.record_careerhub_commit(e.sha,e.subject);
   end loop;
   delete from careerhub_private.commit_scan;
   update careerhub_private.commit_watch set last_sha=head,request_id=null,page=1,scan_head=null,scan_anchor=null,last_checked_at=now(),last_error=null,next_poll_at=now()+interval '2 minutes' where singleton;
   return;
  elsif jsonb_array_length(rows)<100 or w.page>=10 then
   -- Do not silently skip a rewritten history or oversized backlog.
   insert into public.notifications(kind,title,body,dedupe_key) values('system','Ali AI — Commit history needs review','The automatic GitHub monitor could not locate its previous checkpoint. No commits were skipped automatically.','monitor:commit-gap:'||anchor) on conflict(dedupe_key) do nothing;
   delete from careerhub_private.commit_scan;
   update careerhub_private.commit_watch set request_id=null,page=1,scan_head=null,scan_anchor=null,last_error='Previous checkpoint not found',next_poll_at=now()+interval '30 minutes' where singleton;return;
  else
   page_n:=w.page+1;
   select net.http_get(url:='https://api.github.com/repos/waleedshaikh2082-netizen/GCC-CAREER-HUB/commits',params:=jsonb_build_object('sha',head,'per_page','100','page',page_n),headers:=jsonb_build_object('Accept','application/vnd.github+json','User-Agent','GCC-Career-Hub-Commit-Monitor'),timeout_milliseconds:=15000) into req;
   update careerhub_private.commit_watch set request_id=req,requested_at=now(),page=page_n,scan_head=head,scan_anchor=anchor where singleton;return;
  end if;
 end if;
 if w.next_poll_at>now() then return;end if;
 select net.http_get(url:='https://api.github.com/repos/waleedshaikh2082-netizen/GCC-CAREER-HUB/commits',params:=jsonb_build_object('sha',coalesce(w.scan_head,'main'),'per_page','100','page',w.page),headers:=jsonb_build_object('Accept','application/vnd.github+json','User-Agent','GCC-Career-Hub-Commit-Monitor'),timeout_milliseconds:=15000) into req;
 update careerhub_private.commit_watch set request_id=req,requested_at=now() where singleton;
end $$;
revoke all on function careerhub_private.poll_github_commits() from public,anon,authenticated,service_role;

-- Observe managed migration ledger, without changing its tables or triggers.
create table careerhub_private.migration_notifications(version text primary key);
alter table careerhub_private.migration_notifications enable row level security;
revoke all on careerhub_private.migration_notifications from public,anon,authenticated,service_role;
insert into careerhub_private.migration_notifications(version) select version from supabase_migrations.schema_migrations on conflict do nothing;
create function careerhub_private.poll_database_migrations() returns void language plpgsql security invoker set search_path='' as $$
begin
 with recorded as (
  insert into careerhub_private.migration_notifications(version)
  select version from supabase_migrations.schema_migrations on conflict do nothing returning version
 )
 insert into public.notifications(kind,title,body,dedupe_key)
 select 'system','Ali AI — Database migration applied','Schema migration '||left(coalesce(m.name,m.version),160)||' was recorded successfully.','release:migration:'||m.version
 from recorded r join supabase_migrations.schema_migrations m on m.version=r.version
 on conflict(dedupe_key) do nothing;
end $$;
revoke all on function careerhub_private.poll_database_migrations() from public,anon,authenticated,service_role;
select cron.schedule('careerhub-commit-watch','* * * * *',$$select careerhub_private.poll_github_commits();$$);
select cron.schedule('careerhub-migration-watch','* * * * *',$$select careerhub_private.poll_database_migrations();$$);
