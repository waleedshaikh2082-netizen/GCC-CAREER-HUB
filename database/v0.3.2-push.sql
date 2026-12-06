-- V0.3.2 push foundation. Service-only tables; no device endpoints or key material accessible to browser roles.
create table public.push_devices (
 device_id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 endpoint text not null unique check(length(endpoint) between 10 and 4096),
 p256dh text not null check(length(p256dh)=87),
 auth_secret text not null check(length(auth_secret)=22),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index push_devices_owner_idx on public.push_devices(owner_id);
alter table public.push_devices enable row level security;
revoke all on public.push_devices from public,anon,authenticated;
grant select,insert,update,delete on public.push_devices to service_role;
create table careerhub_private.push_keys(singleton boolean primary key default true check(singleton), public_key text not null, private_key text not null);
alter table careerhub_private.push_keys enable row level security;
revoke all on careerhub_private.push_keys from public,anon,authenticated;
grant select,insert on careerhub_private.push_keys to service_role;
create function public.push_keypair(candidate_public text,candidate_private text) returns table(public_key text,private_key text)
language plpgsql security invoker set search_path='' as $$
begin
 insert into careerhub_private.push_keys(public_key,private_key) values(candidate_public,candidate_private) on conflict(singleton) do nothing;
 return query select k.public_key,k.private_key from careerhub_private.push_keys k where singleton=true;
end $$;
revoke all on function public.push_keypair(text,text) from public,anon,authenticated;
grant execute on function public.push_keypair(text,text) to service_role;
create table public.push_test_limits(owner_id uuid primary key references auth.users(id) on delete cascade,last_sent timestamptz not null);
alter table public.push_test_limits enable row level security;
revoke all on public.push_test_limits from public,anon,authenticated;
grant select,insert,update on public.push_test_limits to service_role;
create function public.claim_push_test(p_owner uuid) returns boolean
language plpgsql security invoker set search_path='' as $$
declare n integer;
begin
 insert into public.push_test_limits as l(owner_id,last_sent) values(p_owner,clock_timestamp())
 on conflict(owner_id) do update set last_sent=excluded.last_sent where l.last_sent < excluded.last_sent-interval '60 seconds';
 get diagnostics n=row_count; return n=1;
end $$;
revoke all on function public.claim_push_test(uuid) from public,anon,authenticated;
grant execute on function public.claim_push_test(uuid) to service_role;
