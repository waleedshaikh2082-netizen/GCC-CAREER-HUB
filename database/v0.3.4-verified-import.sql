-- Transactional service-only ingestion of one verified candidate; caller supplies evidence.
create function public.import_verified_vacancy(p_run uuid,p_candidate jsonb)
returns table(result text,job_id text)
language plpgsql security invoker set search_path='' as $$
declare v public.vacancies%rowtype; existing_id text; exact_count integer; uncertain_count integer;
begin
 perform 1 from public.job_search_runs r where r.run_id=p_run and r.status='running' for update;
 if not found then raise exception 'Import requires an active run'; end if;
 v:=jsonb_populate_record(null::public.vacancies,p_candidate);
 if v.country_code is null or v.country_code not in ('KWI','UAE','SAU','QAT','OMN','BHR') or
 nullif(trim(v.job_title),'') is null or nullif(trim(v.source),'') is null or
 coalesce(v.job_link,'') !~ '^https://[^/]+/.+' or coalesce(v.canonical_url,'') !~ '^https://[^/]+/.+' or
 v.last_verified_at is null or v.last_verified_at < now()-interval '24 hours' or v.last_verified_at>now()+interval '5 minutes' or
 v.vacancy_status is distinct from 'active' or coalesce(v.eligibility,'') not in ('eligible','potentially_eligible') or
 nullif(trim(v.eligibility_notes),'') is null or
 (v.application_deadline is not null and v.application_deadline < (now() at time zone 'Asia/Kuwait')::date)
 then raise exception 'Candidate failed import validation';end if;
 -- Serialize trusted importer calls; identify exact matches including previously linked sources.
 perform pg_catalog.pg_advisory_xact_lock(341034);
 select count(*),min(x.job_id) into exact_count,existing_id from public.vacancies x where x.country_code=v.country_code and
 (x.canonical_url=v.canonical_url or (v.dedupe_key is not null and x.dedupe_key=v.dedupe_key)
 or (v.employer_reference is not null and v.company_name is not null and lower(trim(x.company_name))=lower(trim(v.company_name)) and lower(trim(x.employer_reference))=lower(trim(v.employer_reference)))
 or exists(select 1 from public.vacancy_sources s where s.job_id=x.job_id and s.canonical_url=v.canonical_url));
 if exact_count>1 then return query select 'ambiguous'::text,null::text;return;end if;
 if exact_count=1 then
 insert into public.vacancy_sources(job_id,source,job_link,canonical_url) values(existing_id,v.source,v.job_link,v.canonical_url) on conflict on constraint vacancy_sources_pkey do nothing;
 return query select 'duplicate'::text,existing_id;return;
 end if;
 -- Title/company/location similarity alone cannot prove two jobs are identical.
 select count(*) into uncertain_count from public.vacancies x where x.country_code=v.country_code
 and lower(trim(x.job_title))=lower(trim(v.job_title)) and lower(trim(x.company_name))=lower(trim(v.company_name))
 and (x.location is null or v.location is null or lower(trim(x.location))=lower(trim(v.location)))
 and (x.employer_reference is null or v.employer_reference is null);
 if uncertain_count>0 then return query select 'ambiguous'::text,null::text;return;end if;
 insert into public.vacancies as x(country_code,job_title,company_name,location,posted_date,posted_date_note,source,job_link,canonical_url,employer_reference,dedupe_key,recruiter_name,recruiter_email,recruiter_phone,recruiter_linkedin,company_linkedin,job_description,description_kind,application_deadline,last_verified_at,vacancy_status,eligibility,eligibility_notes,match_score,import_run_id)
 values(v.country_code,v.job_title,v.company_name,v.location,v.posted_date,v.posted_date_note,v.source,v.job_link,v.canonical_url,v.employer_reference,v.dedupe_key,v.recruiter_name,v.recruiter_email,v.recruiter_phone,v.recruiter_linkedin,v.company_linkedin,v.job_description,v.description_kind,v.application_deadline,v.last_verified_at,v.vacancy_status,v.eligibility,v.eligibility_notes,v.match_score,p_run)
 returning x.job_id into existing_id;
 insert into public.vacancy_sources(job_id,source,job_link,canonical_url) values(existing_id,v.source,v.job_link,v.canonical_url);
 return query select 'imported'::text,existing_id;
end $$;
revoke all on function public.import_verified_vacancy(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.import_verified_vacancy(uuid,jsonb) to service_role;
