-- Atomic meaningful activity and frozen welcome-back briefing, server clock.
create function public.touch_workspace_activity() returns public.workspace_activity
language plpgsql security invoker set search_path='' as $$
declare t timestamptz:=clock_timestamp(); r public.workspace_activity;
begin
 if not coalesce(public.has_workspace_access(),false) then raise exception 'Workspace access denied' using errcode='42501'; end if;
 insert into public.workspace_activity as a(user_id,last_activity_at,briefing_since,briefing_until)
 values(auth.uid(),t,null,t)
 on conflict(user_id) do update set
 briefing_since=case when a.last_activity_at<t-interval '30 minutes' then a.last_activity_at else a.briefing_since end,
 briefing_until=case when a.last_activity_at<t-interval '30 minutes' then t else coalesce(a.briefing_until,t) end,
 last_activity_at=greatest(a.last_activity_at,t)
 returning * into r;
 return r;
end; $$;
revoke all on function public.touch_workspace_activity() from public,anon,authenticated;
grant execute on function public.touch_workspace_activity() to authenticated;
