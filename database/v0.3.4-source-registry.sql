-- Additive foundation: registry and source-level search audit.
create table public.engineering_companies (
 company_id uuid primary key default gen_random_uuid(),
 company_name text not null check(length(trim(company_name))>0),
 official_website text unique check(official_website ~ '^https://'),
 company_linkedin text check(company_linkedin ~ '^https://([a-z]+\.)?linkedin\.com/company/'),
 industry text,
 country_codes text[] not null default '{}' check(country_codes <@ array['KWI','UAE','SAU','QAT','OMN','BHR']::text[]),
 discovered_at timestamptz not null default now(),
 last_verified_at timestamptz
);
create table public.recruitment_sources (
 source_id uuid primary key default gen_random_uuid(),
 source_name text not null check(length(trim(source_name))>0),
 source_url text not null unique check(source_url ~ '^https://'),
 source_type text not null check(source_type in ('company','portal','agency','social','government','university','association','fair','classified','ats','search','other')),
 company_id uuid references public.engineering_companies(company_id),
 country_codes text[] not null check(cardinality(country_codes)>0 and country_codes <@ array['KWI','UAE','SAU','QAT','OMN','BHR']::text[]),
 discovered_at timestamptz not null default now(),
 last_attempted_at timestamptz,
 last_success_at timestamptz,
 next_check_at timestamptz not null default now(),
 access_status text not null default 'unchecked' check(access_status in ('unchecked','accessible','restricted','unavailable')),
 consecutive_failures integer not null default 0 check(consecutive_failures>=0)
);
create index recruitment_sources_due_idx on public.recruitment_sources(next_check_at);
create table public.source_search_checks (
 run_id uuid not null references public.job_search_runs(run_id),
 source_id uuid not null references public.recruitment_sources(source_id),
 country_code text not null check(country_code in ('KWI','UAE','SAU','QAT','OMN','BHR')),
 checked_at timestamptz not null default now(),
 outcome text not null check(outcome in ('success','restricted','unavailable','partial')),
 discovered_count integer not null default 0 check(discovered_count>=0),
 notes text,
 primary key(run_id,source_id,country_code)
);
create index source_search_checks_source_idx on public.source_search_checks(source_id,checked_at desc);
alter table public.engineering_companies enable row level security;
alter table public.recruitment_sources enable row level security;
alter table public.source_search_checks enable row level security;
revoke all on public.engineering_companies,public.recruitment_sources,public.source_search_checks from public,anon,authenticated;
grant select on public.engineering_companies,public.recruitment_sources,public.source_search_checks to authenticated;
grant select,insert,update on public.engineering_companies,public.recruitment_sources,public.source_search_checks to service_role;
create policy owner_company_read on public.engineering_companies for select to authenticated using ((select public.has_workspace_access()));
create policy owner_sources_read on public.recruitment_sources for select to authenticated using ((select public.has_workspace_access()));
create policy owner_source_checks_read on public.source_search_checks for select to authenticated using ((select public.has_workspace_access()));
