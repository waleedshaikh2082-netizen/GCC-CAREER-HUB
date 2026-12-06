-- Country-specific due queue; never infer six-country coverage from one successful check.
create view public.source_country_queue with (security_invoker=true) as
select s.source_id,s.source_name,s.source_url,s.source_type,s.company_id,c.country_code,
 last_check.checked_at as last_attempted_at,last_check.outcome as last_outcome,
 last_success.checked_at as last_success_at,
 case when last_check.checked_at is null then s.discovered_at
 when last_check.outcome='success' then last_check.checked_at+interval '24 hours'
 else last_check.checked_at+interval '6 hours' end as next_check_at
from public.recruitment_sources s
cross join lateral unnest(s.country_codes) as c(country_code)
left join lateral (select ch.checked_at,ch.outcome from public.source_search_checks ch where ch.source_id=s.source_id and ch.country_code=c.country_code order by ch.checked_at desc,ch.run_id desc limit 1) last_check on true
left join lateral (select ch.checked_at from public.source_search_checks ch where ch.source_id=s.source_id and ch.country_code=c.country_code and ch.outcome='success' order by ch.checked_at desc limit 1) last_success on true;
revoke all on public.source_country_queue from public,anon,authenticated;
grant select on public.source_country_queue to authenticated,service_role;
create index source_checks_country_latest_idx on public.source_search_checks(source_id,country_code,checked_at desc);
