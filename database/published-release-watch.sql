-- Monitor the published site, not the repository. No credentials or client data sent.
create table careerhub_private.release_watch (
 singleton boolean primary key default true check(singleton),
 confirmed_version text not null check(confirmed_version ~ '^[0-9]{1,5}[.][0-9]{1,5}[.][0-9]{1,5}$'),
 candidate_version text,
 request_id bigint,
 phase text not null default 'manifest' check(phase in ('manifest','dashboard')),
 requested_at timestamptz,
 next_poll_at timestamptz not null default now(),
 last_checked_at timestamptz,
 last_error text
);
alter table careerhub_private.release_watch enable row level security;
revoke all on careerhub_private.release_watch from public,anon,authenticated,service_role;
insert into careerhub_private.release_watch(confirmed_version) values ('0.3.5');

create function careerhub_private.poll_published_release() returns void
language plpgsql security invoker set search_path='' as $$
declare w careerhub_private.release_watch%rowtype; response record; v text; req bigint;
begin
 select * into w from careerhub_private.release_watch where singleton for update;
 if w.request_id is not null then
  select status_code,content,timed_out,error_msg into response from net._http_response where id=w.request_id;
  if not found and w.requested_at>now()-interval '2 minutes' then return;end if;
  if not found or response.status_code is distinct from 200 or coalesce(response.timed_out,false) or response.error_msg is not null then
   update careerhub_private.release_watch set request_id=null,phase='manifest',candidate_version=null,last_error='Published site check failed',next_poll_at=now()+interval '5 minutes' where singleton;
   return;
  end if;
  if w.phase='manifest' then
   begin v:=response.content::jsonb->>'version';exception when others then v:=null;end;
   if v is null or v !~ '^[0-9]{1,5}[.][0-9]{1,5}[.][0-9]{1,5}$' then
    update careerhub_private.release_watch set request_id=null,last_error='Invalid live version manifest',next_poll_at=now()+interval '5 minutes' where singleton;return;
   end if;
   if string_to_array(v,'.')::int[] > string_to_array(w.confirmed_version,'.')::int[] then
    select net.http_get(url:='https://waleedshaikh2082-netizen.github.io/GCC-CAREER-HUB/index.html',params:=jsonb_build_object('_',extract(epoch from now())::bigint),timeout_milliseconds:=10000) into req;
    update careerhub_private.release_watch set request_id=req,phase='dashboard',candidate_version=v,requested_at=now(),last_error=null where singleton;return;
   end if;
   update careerhub_private.release_watch set request_id=null,last_checked_at=now(),last_error=null,next_poll_at=now()+interval '5 minutes' where singleton;return;
  end if;
  if w.candidate_version is not null and w.candidate_version ~ '^[0-9]{1,5}[.][0-9]{1,5}[.][0-9]{1,5}$'
     and strpos(coalesce(response.content,''),'<span class="version">V'||w.candidate_version||'</span>')>0
     and string_to_array(w.candidate_version,'.')::int[]>string_to_array(w.confirmed_version,'.')::int[] then
   insert into public.notifications(kind,title,body,dedupe_key)
   values('system','GCC Career Hub — V'||w.candidate_version||' is live','The public version manifest and dashboard agree. Open GCC Career Hub to update.','release:'||w.candidate_version||':published:update-available') on conflict(dedupe_key) do nothing;
   update careerhub_private.release_watch set confirmed_version=w.candidate_version,last_checked_at=now(),last_error=null where singleton;
  else
   update careerhub_private.release_watch set last_error='Live dashboard and manifest do not yet agree' where singleton;
  end if;
  update careerhub_private.release_watch set request_id=null,phase='manifest',candidate_version=null,next_poll_at=now()+interval '5 minutes' where singleton;return;
 end if;
 if w.next_poll_at>now() then return;end if;
 select net.http_get(url:='https://waleedshaikh2082-netizen.github.io/GCC-CAREER-HUB/version.json',params:=jsonb_build_object('_',extract(epoch from now())::bigint),timeout_milliseconds:=10000) into req;
 update careerhub_private.release_watch set request_id=req,requested_at=now(),phase='manifest' where singleton;
end $$;
revoke all on function careerhub_private.poll_published_release() from public,anon,authenticated,service_role;
select cron.schedule('careerhub-published-release-watch','* * * * *',$$select careerhub_private.poll_published_release();$$);
