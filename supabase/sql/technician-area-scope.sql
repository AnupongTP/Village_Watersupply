-- Manual upgrade: scope technician accounts by 33 area codes (4 districts + 29 local authorities).
-- Derived from production definitions in output/prod-functions-2026-11-30.json.
-- Preserves function signatures, security definer attributes, owners, and ACLs.
begin;

-- 1. Precondition check: required baseline functions must exist before any change.
do $$ begin
 if to_regprocedure('app.visible(app.accounts,text)') is null
 or to_regprocedure('app.account_json(app.accounts)') is null
 or to_regprocedure('app.context(text,boolean)') is null
 or to_regprocedure('api.open_session(jsonb)') is null
 or to_regprocedure('api.auth_job_begin(text,text,jsonb,uuid,text,text)') is null
 or to_regprocedure('api.auth_job_finish(text,uuid,uuid,uuid,text)') is null
 or to_regprocedure('api.account_mutate(text,text,jsonb,uuid,text)') is null
 or to_regprocedure('api.execute(text,text,jsonb,uuid,text)') is null
 or to_regprocedure('app.dashboard(app.accounts)') is null
 or to_regprocedure('app.system_json(app.water_systems,app.accounts)') is null
 or to_regprocedure('app.system_history_values(jsonb,app.accounts)') is null
 or to_regprocedure('app.mutate(app.accounts,text,jsonb,uuid,text)') is null
 or to_regprocedure('api.intake(jsonb)') is null
 or to_regprocedure('api.processor_commit(jsonb)') is null
 or to_regprocedure('app.entity_history(app.accounts,text,integer)') is null
 or to_regprocedure('app.audit_commit(app.accounts,uuid,text,text,text,text,text,jsonb,jsonb,text,jsonb)') is null then
  raise exception 'VWS_AREA_SCOPE_BASELINE_REQUIRED';
 end if;
end $$;

-- 2. Create app.areas table (idempotent) with RLS and vws_executor permissions.
create table if not exists app.areas(
 code text primary key,
 kind text not null check(kind in('DISTRICT','AUTHORITY')),
 slug text unique not null,
 label text not null,
 district text not null references app.districts(name),
 authority_name text,
 sort_order int not null unique,
 check((kind='AUTHORITY')=(authority_name is not null))
);
alter table app.areas enable row level security;
do $$ begin
 if not exists(select 1 from pg_policies where schemaname='app' and tablename='areas' and policyname='executor_only') then
  create policy executor_only on app.areas to vws_executor using(true) with check(true);
 end if;
end $$;
grant select,insert,update,delete on app.areas to vws_executor;
revoke all on app.areas from public,anon,authenticated;

-- 3. Seed the 33 canonical areas (4 districts first, then 29 authorities, matching assets/js/area-routes.js).
insert into app.areas(code,kind,slug,label,district,authority_name,sort_order) values
 ('MPYAO','DISTRICT','mueang-phayao','อำเภอเมืองพะเยา','เมืองพะเยา',null,1),
 ('MCHAI','DISTRICT','mae-chai','อำเภอแม่ใจ','แม่ใจ',null,2),
 ('DKTAI','DISTRICT','dok-kham-tai','อำเภอดอกคำใต้','ดอกคำใต้',null,3),
 ('PKYAO','DISTRICT','phu-kam-yao','อำเภอภูกามยาว','ภูกามยาว',null,4),
 ('TM-PYAO','AUTHORITY','tm-phayao','ทม.พะเยา · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลเมืองพะเยา',5),
 ('TT-MKA','AUTHORITY','tt-mae-ka','ทต.แม่กา · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลแม่กา',6),
 ('OBT-MNR','AUTHORITY','obt-mae-na-ruea','อบต.แม่นาเรือ · อ.เมืองพะเยา','เมืองพะเยา','อบต.แม่นาเรือ',7),
 ('OBT-MSAI','AUTHORITY','obt-mae-sai','อบต.แม่ใส · อ.เมืองพะเยา','เมืองพะเยา','อบต.แม่ใส',8),
 ('OBT-BTUN','AUTHORITY','obt-ban-tun','อบต.บ้านตุ่น · อ.เมืองพะเยา','เมืองพะเยา','อบต.บ้านตุ่น',9),
 ('TT-BSANG','AUTHORITY','tt-ban-sang','ทต.บ้านสาง · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลบ้านสาง',10),
 ('TT-SPM','AUTHORITY','tt-san-pa-muang','ทต.สันป่าม่วง · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลสันป่าม่วง',11),
 ('TT-BTOM','AUTHORITY','tt-ban-tom','ทต.บ้านต๋อม · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลบ้านต๋อม',12),
 ('TT-BTAM','AUTHORITY','tt-ban-tam','ทต.บ้านต๊ำ · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลบ้านต๊ำ',13),
 ('TT-TCP','AUTHORITY','tt-tha-cham-pi','ทต.ท่าจำปี · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลท่าจำปี',14),
 ('TT-MPUEM','AUTHORITY','tt-mae-puem','ทต.แม่ปืม · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลแม่ปืม',15),
 ('TT-BMAI','AUTHORITY','tt-ban-mai','ทต.บ้านใหม่ · อ.เมืองพะเยา','เมืองพะเยา','เทศบาลตำบลบ้านใหม่',16),
 ('TT-MCHAI','AUTHORITY','tt-mae-chai','ทต.แม่ใจ · อ.แม่ใจ','แม่ใจ','เทศบาลตำบลแม่ใจ',17),
 ('TT-RCP','AUTHORITY','tt-ruam-chai-phatthana','ทต.รวมใจพัฒนา · อ.แม่ใจ','แม่ใจ','เทศบาลตำบลรวมใจพัฒนา',18),
 ('TT-STHOI','AUTHORITY','tt-si-thoi','ทต.ศรีถ้อย · อ.แม่ใจ','แม่ใจ','เทศบาลตำบลศรีถ้อย',19),
 ('OBT-MSUK','AUTHORITY','obt-mae-suk','อบต.แม่สุก · อ.แม่ใจ','แม่ใจ','อบต.แม่สุก',20),
 ('TT-PFAEK','AUTHORITY','tt-pa-faek','ทต.ป่าแฝก · อ.แม่ใจ','แม่ใจ','เทศบาลตำบลป่าแฝก',21),
 ('TT-BLAO','AUTHORITY','tt-ban-lao','ทต.บ้านเหล่า · อ.แม่ใจ','แม่ใจ','เทศบาลตำบลบ้านเหล่า',22),
 ('TT-CRAT','AUTHORITY','tt-charoen-rat','ทต.เจริญราษฎร์ · อ.แม่ใจ','แม่ใจ','เทศบาลตำบลเจริญราษฎร์',23),
 ('TM-DKTAI','AUTHORITY','tm-dok-kham-tai','ทม.ดอกคำใต้ · อ.ดอกคำใต้','ดอกคำใต้','เทศบาลเมืองดอกคำใต้',24),
 ('OBT-KWIANG','AUTHORITY','obt-khue-wiang','อบต.คือเวียง · อ.ดอกคำใต้','ดอกคำใต้','อบต.คือเวียง',25),
 ('OBT-BPIN','AUTHORITY','obt-ban-pin','อบต.บ้านปิน · อ.ดอกคำใต้','ดอกคำใต้','อบต.บ้านปิน',26),
 ('OBT-DKTAI','AUTHORITY','obt-dok-kham-tai','อบต.ดอกคำใต้ · อ.ดอกคำใต้','ดอกคำใต้','อบต.ดอกคำใต้',27),
 ('OBT-CPWAI','AUTHORITY','obt-cham-pa-wai','อบต.จำป่าหวาย · อ.เมืองพะเยา','เมืองพะเยา','อบต.จำป่าหวาย',28),
 ('TT-BTHAM','AUTHORITY','tt-ban-tham','ทต.บ้านถ้ำ · อ.ดอกคำใต้','ดอกคำใต้','เทศบาลตำบลบ้านถ้ำ',29),
 ('OBT-DSC','AUTHORITY','obt-don-si-chum','อบต.ดอนศรีชุม · อ.ดอกคำใต้','ดอกคำใต้','อบต.ดอนศรีชุม',30),
 ('OBT-SKONG','AUTHORITY','obt-san-khong','อบต.สันโค้ง · อ.ดอกคำใต้','ดอกคำใต้','อบต.สันโค้ง',31),
 ('OBT-MING','AUTHORITY','obt-mae-ing','อบต.แม่อิง · อ.ภูกามยาว','ภูกามยาว','อบต.แม่อิง',32),
 ('TT-DCHEN','AUTHORITY','tt-dong-chen','ทต.ดงเจน · อ.ภูกามยาว','ภูกามยาว','เทศบาลตำบลดงเจน',33)
on conflict (code) do update set
 kind=excluded.kind,
 slug=excluded.slug,
 label=excluded.label,
 district=excluded.district,
 authority_name=excluded.authority_name,
 sort_order=excluded.sort_order;

-- 4. Verify all 29 authority_name entries exist in app.villages before proceeding.
do $$
declare missing_name text;
begin
 select ar.authority_name into missing_name
 from app.areas ar
 where ar.kind='AUTHORITY'
   and not exists(select 1 from app.villages v where v.local_authority=ar.authority_name)
 order by ar.sort_order limit 1;
 if missing_name is not null then
  raise exception 'VWS_AREA_AUTHORITY_MISSING:%',missing_name;
 end if;
end $$;

-- 5. Add area_code to app.accounts.
alter table app.accounts add column if not exists area_code text references app.areas(code);

-- 6. Area visibility check (app.visible remains untouched).
create or replace function app.visible_area(c app.accounts, d text, la text) returns boolean
language sql stable set search_path=pg_catalog,public,app as $$
 select case
  when c.role='ADMIN' then true
  when c.role='TECHNICIAN' and c.area_code is not null then exists(
   select 1 from app.areas ar
   where ar.code=c.area_code
     and ar.district=d
     and (
      (ar.kind='AUTHORITY' and ar.authority_name=la)
      or (ar.kind='DISTRICT' and exists(
       select 1 from app.areas sub
       where sub.kind='AUTHORITY' and sub.district=ar.district and sub.authority_name=la
      ))
     )
  )
  else false
 end
$$;
-- PostgreSQL requires the new function owner to have CREATE on its schema.
do $$
declare needs_schema_create boolean := not has_schema_privilege('vws_executor', 'app', 'CREATE');
begin
 if needs_schema_create then
  grant create on schema app to vws_executor;
 end if;
 alter function app.visible_area(app.accounts,text,text) owner to vws_executor;
 if needs_schema_create then
  revoke create on schema app from vws_executor;
 end if;
end $$;
revoke all on function app.visible_area(app.accounts,text,text) from public,anon,authenticated;
grant execute on function app.visible_area(app.accounts,text,text) to vws_executor;

-- 7. Update account representation and session/context guards.
create or replace function app.account_json(a app.accounts)
 returns jsonb
 language sql
 stable
 set search_path to 'pg_catalog', 'public', 'app'
as $function$
 select jsonb_build_object('userId',a.actor_id,'username',a.username,'displayName',a.display_name,'role',a.role,'status',a.status,'district',a.district,
 'areaCode',a.area_code,'areaLabel',(select ar.label from app.areas ar where ar.code=a.area_code),
 'mustChangePassword',false,'recordVersion',app.version(to_jsonb(a)),'lastLoginAt',a.last_login_at) $function$;

create or replace function app.context(t text, allow_password boolean default false)
 returns app.accounts
 language plpgsql
 set search_path to 'pg_catalog', 'public', 'app'
as $function$
declare s app.sessions;a app.accounts;begin
 -- Global authority gate gives deterministic ordering for this initial candidate. Benchmark before partitioning it.
 perform 1 from app.authority for update;
 select * into s from app.sessions where token_hash=t for update;
 if not found then raise exception 'SESSION_INVALID';end if;
 if s.revoked_at is not null then raise exception 'SESSION_REVOKED';end if;
 if s.expires_at<=clock_timestamp() then raise exception 'SESSION_EXPIRED';end if;
 if s.last_activity_at<clock_timestamp()-interval '30 minutes' then raise exception 'SESSION_IDLE_EXPIRED';end if;
 select a0.* into a from app.accounts a0 join app.identities i using(actor_id)
 where a0.actor_id=s.actor_id and history.vws_auth_session_exists(s.auth_session_id,i.auth_user_id) for update of a0;
 if not found then raise exception 'AUTH_ACCOUNT_DELETED';end if;
 if a.status<>'ACTIVE' then raise exception 'AUTH_ACCOUNT_DISABLED';end if;
 if s.auth_epoch<>a.entitlement_version then raise exception 'SESSION_REVOKED';end if;
 if a.role='TECHNICIAN' and coalesce(a.district,'')='' then raise exception 'ACCOUNT_DISTRICT_REQUIRED';end if;
 if a.role='TECHNICIAN' and coalesce(a.area_code,'')='' then raise exception 'ACCOUNT_AREA_REQUIRED';end if;
 return a;end $function$;

create or replace function api.open_session(p jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app'
as $function$
declare a app.accounts;begin
 perform 1 from app.authority for update;
 select a0.* into a from app.accounts a0 join app.identities i using(actor_id)where i.auth_user_id=(p->>'authId')::uuid and a0.username_normalized=lower(btrim(p->>'username'))for update of a0;
 if not found or a.status<>'ACTIVE' then raise exception 'AUTH_INVALID';end if;
 if not history.vws_auth_session_exists((p->>'sessionId')::uuid,(p->>'authId')::uuid)then raise exception 'SESSION_INVALID';end if;
 if a.role='TECHNICIAN' and nullif(a.district,'')is null then raise exception 'ACCOUNT_DISTRICT_REQUIRED';end if;
 if a.role='TECHNICIAN' and nullif(a.area_code,'')is null then raise exception 'ACCOUNT_AREA_REQUIRED';end if;
 insert into app.sessions(token_hash,actor_id,auth_session_id,auth_cipher,auth_epoch)values(p->>'tokenHash',a.actor_id,(p->>'sessionId')::uuid,p->>'cipher',a.entitlement_version);
 update app.accounts set last_login_at=now()where actor_id=a.actor_id returning * into a;
 return jsonb_build_object('user',app.account_json(a));end $function$;

-- 8. Update account creation and update functions to require areaCode and derive district from app.areas.
create or replace function api.auth_job_begin(t text, act text, p jsonb, mid uuid, rhash text, cipher text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare c app.accounts;a app.accounts;j integration.auth_jobs;req jsonb;ident text;begin
 c=app.context(t,act='auth.changePassword');
 if act<>'auth.changePassword'and c.role<>'ADMIN'then raise exception 'FORBIDDEN';end if;
 if act not in('technicians.create','technicians.resetPassword','auth.changePassword')or mid is null or length(coalesce(rhash,''))<>64 then raise exception 'VALIDATION_FAILED';end if;
 select * into j from integration.auth_jobs where job_id=mid;
 if found then if j.request_hash<>rhash or j.actor_id<>c.actor_id then raise exception 'IDEMPOTENCY_CONFLICT';end if;
  return jsonb_build_object('jobId',j.job_id,'state',j.state,'result',j.result);end if;
 req=p;
 if act='technicians.create'then
  if nullif(btrim(p->>'username'),'')is null or nullif(btrim(p->>'displayName'),'')is null or not exists(select 1 from app.areas where code=p->>'areaCode')then raise exception 'VALIDATION_FAILED';end if;
  if exists(select 1 from app.accounts where username_normalized=lower(btrim(p->>'username')))then raise exception 'USERNAME_IN_USE';end if;
  ident='vws-'||mid::text||'@'||(p->>'identityDomain');
  if ident !~ '^[a-z0-9@.\-]+$' or position('@'in ident)=0 then raise exception 'VALIDATION_FAILED';end if;
 else
  select * into a from app.accounts where actor_id=case when act='auth.changePassword'then c.actor_id else p->>'userId'end for update;
  if not found or (act<>'auth.changePassword'and a.role<>'TECHNICIAN')then raise exception 'NOT_FOUND';end if;
  if act<>'auth.changePassword'and app.version(to_jsonb(a)) is distinct from p->>'expectedVersion'then raise exception 'CONFLICT';end if;
  req=req||jsonb_build_object('userId',a.actor_id,'approvedVersion',a.record_version);ident=a.login_identity;
  if act='technicians.resetPassword'then
   update app.accounts set status='RESET_PENDING',entitlement_version=entitlement_version+1 where actor_id=a.actor_id;
   update app.sessions set revoked_at=now()where actor_id=a.actor_id;
  end if;
 end if;
 insert into integration.auth_jobs(job_id,request_hash,actor_id,token_hash,action,request,credential_cipher,provider_identity,target_auth_id)
 values(mid,rhash,c.actor_id,t,act,req,cipher,ident,(select auth_user_id from app.identities where actor_id=a.actor_id));
 perform app.touch(t);return jsonb_build_object('jobId',mid,'state','PENDING');end $function$;

create or replace function api.auth_job_finish(t text, mid uuid, auth_id uuid, session_id uuid default null::uuid, new_cipher text default null::text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare c app.accounts;a app.accounts;j integration.auth_jobs;b jsonb;r jsonb;actor text;ar app.areas;begin
 c=app.context(t,true);select * into j from integration.auth_jobs where job_id=mid for update;
 if not found or j.actor_id<>c.actor_id then raise exception 'FORBIDDEN';end if;
 if j.state='COMMITTED'then return j.result;end if;
 if j.action<>'auth.changePassword'and c.role<>'ADMIN'then raise exception 'FORBIDDEN';end if;
 if not history.vws_auth_identity_matches(auth_id,j.provider_identity)then raise exception 'AUTH_PROVIDER_MISMATCH';end if;
 if j.action='technicians.create'then
  select * into ar from app.areas where code=j.request->>'areaCode';
  if not found then raise exception 'VALIDATION_FAILED';end if;
  actor='USR-'||gen_random_uuid()::text;
  insert into app.identities(actor_id,auth_user_id)values(actor,auth_id);
  insert into app.accounts(actor_id,username,display_name,role,district,area_code,login_identity,must_change_password)
   values(actor,btrim(j.request->>'username'),btrim(j.request->>'displayName'),'TECHNICIAN',ar.district,ar.code,j.provider_identity,false)returning * into a;
 else
  select * into a from app.accounts where actor_id=j.request->>'userId'for update;
  if not found or a.record_version<>(j.request->>'approvedVersion')::bigint then raise exception 'CONFLICT';end if;
  b=to_jsonb(a);
  update app.accounts set status='ACTIVE',must_change_password=false,record_version=record_version+1,
   entitlement_version=entitlement_version+1,updated_at=now()where actor_id=a.actor_id returning * into a;
  update app.sessions set revoked_at=now()where actor_id=a.actor_id;
  if j.action='auth.changePassword'then
   if not history.vws_auth_session_exists(session_id,auth_id)then raise exception 'SESSION_INVALID';end if;
   update app.sessions set revoked_at=null,auth_session_id=session_id,auth_cipher=new_cipher,auth_epoch=a.entitlement_version,last_activity_at=now()where token_hash=t;
  end if;
 end if;
 r=app.audit_commit(c,mid,j.request_hash,case when j.action='technicians.create'then 'TECHNICIAN_CREATE'when j.action='auth.changePassword'then 'USER_PASSWORD_CHANGE'else 'TECHNICIAN_RESET_PASSWORD'end,
 'USER',a.actor_id,a.district,b,to_jsonb(a)-'login_identity','',jsonb_build_object('user',app.account_json(a)));
 update integration.auth_jobs set state='COMMITTED',result=r,credential_cipher=null,target_auth_id=auth_id,error_code=null where job_id=mid;return r;
end $function$;

create or replace function api.account_mutate(t text, act text, p jsonb, mid uuid, rhash text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare c app.accounts;a app.accounts;b jsonb;r jsonb;prev integration.mutations;ar app.areas;begin
 c=app.context(t);if c.role<>'ADMIN'then raise exception 'FORBIDDEN';end if;
 select * into prev from integration.mutations where mutation_id=mid;
 if found then if prev.actor_id<>c.actor_id or prev.request_hash<>rhash then raise exception 'IDEMPOTENCY_CONFLICT';end if;return prev.result;end if;
 if mid is null or length(coalesce(rhash,''))<>64 then raise exception 'IDEMPOTENCY_REQUIRED';end if;
 select * into a from app.accounts where actor_id=p->>'userId'and role='TECHNICIAN'for update;
 if not found then raise exception 'NOT_FOUND';end if;
 if app.version(to_jsonb(a)) is distinct from p->>'expectedVersion'then raise exception 'CONFLICT';end if;b=to_jsonb(a);
 if act='technicians.update'then
  select * into ar from app.areas where code=p->>'areaCode';
  if nullif(btrim(p->>'username'),'')is null or nullif(btrim(p->>'displayName'),'')is null or not found then raise exception 'VALIDATION_FAILED';end if;
  update app.accounts set username=btrim(p->>'username'),display_name=btrim(p->>'displayName'),district=ar.district,area_code=ar.code,record_version=record_version+1,
   entitlement_version=entitlement_version+1,updated_at=now()where actor_id=a.actor_id returning * into a;
 elsif act in('technicians.enable','technicians.disable')then
  if act='technicians.enable' and coalesce(a.area_code,'')='' then raise exception 'ACCOUNT_AREA_REQUIRED';end if;
  update app.accounts set status=case when act='technicians.enable'then 'ACTIVE'else 'DISABLED'end,record_version=record_version+1,
   entitlement_version=entitlement_version+1,updated_at=now()where actor_id=a.actor_id returning * into a;
 elsif act='technicians.delete'then
  if nullif(btrim(p->>'reason'),'')is null then raise exception 'VALIDATION_FAILED';end if;
  update app.identities set retired_at=now()where actor_id=a.actor_id;
  insert into app.entity_ledger(entity_type,entity_id,deleted_at,deletion_mutation,district)values('USER',a.actor_id,now(),mid,a.district);
  delete from app.accounts where actor_id=a.actor_id;
  -- No password/credential in cleanup job; provider deletion retries independently.
  insert into integration.auth_jobs(job_id,request_hash,actor_id,token_hash,action,request,target_auth_id)
  select mid,rhash,c.actor_id,t,'AUTH_DELETE',jsonb_build_object('userId',a.actor_id),auth_user_id from app.identities where actor_id=a.actor_id;
 else raise exception 'UNKNOWN_ACTION';end if;
 update app.sessions set revoked_at=now()where actor_id=a.actor_id;
 r=app.audit_commit(c,mid,rhash,case act when 'technicians.update'then 'TECHNICIAN_UPDATE'when 'technicians.enable'then 'TECHNICIAN_ENABLE'when 'technicians.disable'then 'TECHNICIAN_DISABLE'else 'TECHNICIAN_DELETE'end,
 'USER',a.actor_id,a.district,b-'login_identity',case when act='technicians.delete'then null else to_jsonb(a)-'login_identity'end,p->>'reason',
 jsonb_build_object('user',case when act='technicians.delete'then null else app.account_json(a)end,'deleted',act='technicians.delete','authCleanupPending',act='technicians.delete'));
 perform app.touch(t);return r;end $function$;

-- 9. Update data read/write functions to enforce app.visible_area.
create or replace function app.system_json(s app.water_systems, c app.accounts)
 returns jsonb
 language plpgsql
 stable
 set search_path to 'pg_catalog', 'public', 'app'
as $function$
declare j jsonb;g jsonb;shared jsonb;begin
 j=app.compat(to_jsonb(s)-'record_version'-'last_mutation_id');g=app.guard(s.system_id);
 if c.role='TECHNICIAN' and nullif(s.shared_villages_json,'') is not null then
  select coalesce(jsonb_agg(x),'[]') into shared from jsonb_array_elements(s.shared_villages_json::jsonb)x where exists
  (select 1 from app.villages v where v.village_id=coalesce(x->>'village_id',x->>'villageIdRef') and app.visible_area(c,v.district,v.local_authority));
  j=j||jsonb_build_object('shared_villages_json',shared::text,'shared_village_name','');
 end if;
 return j||jsonb_build_object('recordVersion',app.version(to_jsonb(s)),'managementMutable',(g->>'mutable')::bool,'processingGuard',g,
 'publicVisible',s.latitude is not null and s.longitude is not null and(g->>'mutable')::bool,
 'publicSuppressionReasons',case when not(g->>'mutable')::bool then '["RAW_NOT_PROCESSED"]'::jsonb when s.latitude is null or s.longitude is null then '["MISSING_COORDINATE"]'::jsonb else '[]'::jsonb end,
 'village',(select app.village_json(v) from app.villages v where v.village_id=s.village_id));end $function$;

create or replace function app.system_history_values(j jsonb, c app.accounts)
 returns jsonb
 language plpgsql
 stable strict
 set search_path to 'pg_catalog', 'app'
as $function$
declare result jsonb;shared jsonb;shared_input jsonb;begin
 result=app.pick(j,array['system_name','latitude','longitude','owner_type','responsible_agency','system_type','water_source_type','capacity_m3_hr','usage_type','households_served','construction_year_be','operational_status','utility_water_quality','drinking_water_quality','water_quantity','shared_with_other_village','shared_village_name','establishment_type','establishment_agency','transfer_year_be','transfer_agency','transfer_other','transfer_document_status','transfer_document_url','usage_types_json','quality_failure_categories_json','quality_failure_detail','water_pressure','year_round_status','available_months_json','beneficiaries','monthly_production_cost','monthly_service_revenue','water_tariff','service_agency','water_source_detail','surface_water_type','surface_water_agency','shared_villages_json','system_id','village_id','source_excel_row','system_no','construction_year_ce','created_at','updated_at','record_version','last_mutation_id']);
 -- Match the existing Technician read contract for shared villages.
 if c.role='TECHNICIAN'and nullif(result->>'shared_villages_json','')is not null then
  begin
   shared_input=(result->>'shared_villages_json')::jsonb;
   if jsonb_typeof(shared_input)<>'array'then raise invalid_parameter_value;end if;
   select coalesce(jsonb_agg(x),'[]')into shared from jsonb_array_elements(shared_input)x
   where exists(select 1 from app.villages v where v.village_id=coalesce(x->>'village_id',x->>'villageIdRef')and app.visible_area(c,v.district,v.local_authority));
   result=result||jsonb_build_object('shared_villages_json',shared::text,'shared_village_name','');
  exception when invalid_text_representation or invalid_parameter_value then
   -- Keep the other historical values usable without leaking unscopable text.
   result=(result-'shared_villages_json'-'shared_village_name')||jsonb_build_object('historyRedactedFields',jsonb_build_array('shared_villages_json','shared_village_name'));
  end;
 end if;
 return result;end
$function$;

create or replace function app.dashboard(c app.accounts)
 returns jsonb
 language sql
 stable
 set search_path to 'pg_catalog', 'public', 'app'
as $function$
 select jsonb_build_object('generatedAt',clock_timestamp(),'sourceRevision',(select revision from app.authority),'epoch',(select epoch from app.authority),
 'villages',coalesce((select jsonb_agg(app.village_json(v) order by v.village_id) from app.villages v where app.visible_area(c,v.district,v.local_authority)),'[]'),
 'waterSystems',coalesce((select jsonb_agg(app.system_json(s,c) order by s.system_id) from app.water_systems s join app.villages v using(village_id) where app.visible_area(c,v.district,v.local_authority)),'[]'),
 'waterSources',coalesce((select jsonb_agg(app.compat(to_jsonb(s)-'record_version'-'last_mutation_id')||jsonb_build_object('publicVisible',(app.village_json(v)->>'publicVisible')::bool,'publicSuppressionReasons',case when(app.village_json(v)->>'publicVisible')::bool then '[]'::jsonb else '["VILLAGE_SUPPRESSED"]'::jsonb end) order by s.source_id) from app.village_water_sources s join app.villages v using(village_id) where app.visible_area(c,v.district,v.local_authority)),'[]')) $function$;

create or replace function app.mutate(c app.accounts, act text, p jsonb, mid uuid, rhash text)
 returns jsonb
 language plpgsql
 set search_path to 'pg_catalog', 'public', 'app', 'integration', 'history', 'ingest'
as $function$
declare s app.water_systems;v app.villages;v_after app.villages;b jsonb;a jsonb;prev integration.mutations;d text;id text;kind text;tbl text;pk text;patch jsonb;q text;k text;g jsonb;
begin
 if mid is null or length(coalesce(rhash,''))<>64 then raise exception 'IDEMPOTENCY_REQUIRED';end if;
 select * into prev from integration.mutations where mutation_id=mid;
 if found then if prev.actor_id<>c.actor_id or prev.request_hash<>rhash then raise exception 'IDEMPOTENCY_CONFLICT';end if;return prev.result;end if;
 if act in('data.updateWaterSystem','data.deleteWaterSystem') then
  id=p->>'systemId';kind='WATER_SYSTEM';
  select * into s from app.water_systems where system_id=id for update;
  if not found then raise exception 'NOT_FOUND';end if;
  select * into v from app.villages where village_id=s.village_id;
  d=v.district;if not app.visible_area(c,v.district,v.local_authority) then raise exception 'FORBIDDEN';end if;
  if app.version(to_jsonb(s)) is distinct from p->>'expectedVersion' then raise exception 'CONFLICT';end if;
  g=app.guard(id);if not(g->>'mutable')::bool then raise exception 'PROCESSING_NOT_READY';end if;
  b=to_jsonb(s);
  if act='data.deleteWaterSystem' then
   if length(btrim(coalesce(p->>'reason','')))=0 then raise exception 'VALIDATION_FAILED';end if;
   insert into app.entity_ledger(entity_type,entity_id,deleted_at,deletion_mutation,district)values(kind,id,now(),mid,d)
    on conflict(entity_type,entity_id)do update set deleted_at=excluded.deleted_at,deletion_mutation=excluded.deletion_mutation;
   delete from app.water_systems where system_id=id;a=null;
  else
   -- Gateway canonicalizes with the original pure GAS field-group validator. SQL also excludes identity/provenance keys.
   patch=p->'intended';if patch is null or jsonb_typeof(patch)<>'object' then raise exception 'VALIDATION_FAILED';end if;
   if patch ? 'village_id' and (patch->>'village_id') is distinct from s.village_id then
    select * into v_after from app.villages where village_id=patch->>'village_id';
    if not found or not app.visible_area(c,v_after.district,v_after.local_authority) then raise exception 'FORBIDDEN';end if;
   end if;
   if exists(select 1 from jsonb_object_keys(patch)x where x not in(select column_name from information_schema.columns where table_schema='app' and table_name='water_systems')
     or x in('system_id','village_id','source_excel_row','system_no','created_at','record_version','last_mutation_id')) then raise exception 'IMMUTABLE_FIELD';end if;
   a=b||patch||jsonb_build_object('updated_at',clock_timestamp(),'record_version',s.record_version+1,'last_mutation_id',mid);
   select * into s from jsonb_populate_record(null::app.water_systems,a);
   select * into v_after from app.villages where village_id=s.village_id;
   if not found or not app.visible_area(c,v_after.district,v_after.local_authority) then raise exception 'FORBIDDEN';end if;
   if (s.latitude is null) <> (s.longitude is null) then raise exception 'VALIDATION_FAILED';end if;
   if s.latitude not between -90 and 90 or s.longitude not between -180 and 180 then raise exception 'VALIDATION_FAILED';end if;
   perform app.upsert_row('water_systems','system_id',to_jsonb(s));
   a=to_jsonb(s);
  end if;
  return app.audit_commit(c,mid,rhash,case when a is null then 'SYSTEM_DELETE' else 'SYSTEM_UPDATE' end,kind,id,d,b,a,p->>'reason',
   case when a is null then jsonb_build_object('deleted',true,'systemId',id)else jsonb_build_object('system',app.system_json(s,c))end);
 elsif act='data.adminMutate' then
  if c.role<>'ADMIN' then raise exception 'FORBIDDEN';end if;
  kind=p->>'entityType';id=p->>'entityId';patch=p->'patch';
  if kind='VILLAGE' then tbl='villages';pk='village_id';elsif kind='WATER_SOURCE' then tbl='village_water_sources';pk='source_id';else raise exception 'VALIDATION_FAILED';end if;
  execute format('select to_jsonb(t) from app.%I t where %I=$1 for update',tbl,pk)into b using id;
  if p->>'operation'='INSERT' then
   if b is not null or exists(select 1 from app.entity_ledger where entity_type=kind and entity_id=id)then raise exception 'CONFLICT';end if;
   a=patch||jsonb_build_object(pk,id,'record_version',1,'last_mutation_id',mid);
  else
   if b is null then raise exception 'NOT_FOUND';end if;
   if app.version(b) is distinct from p->>'expectedVersion' then raise exception 'CONFLICT';end if;
   a=b||coalesce(patch,'{}')||jsonb_build_object('record_version',(b->>'record_version')::bigint+1,'last_mutation_id',mid);
  end if;
  if exists(select 1 from jsonb_object_keys(coalesce(patch,'{}'))x where x in(pk,'source_excel_row','source_order','created_at','record_version','last_mutation_id') or not exists
   (select 1 from information_schema.columns where table_schema='app' and table_name=tbl and column_name=x)) then raise exception 'IMMUTABLE_FIELD';end if;
  if p->>'operation'='DELETE' then
   if nullif(btrim(p->>'reason'),'')is null then raise exception 'VALIDATION_FAILED';end if;
   execute format('delete from app.%I where %I=$1',tbl,pk)using id;a=null;
  else
   perform app.upsert_row(tbl,pk,a);
  end if;
  d=case when kind='VILLAGE' then coalesce(a->>'district',b->>'district')else(select district from app.villages where village_id=coalesce(a->>'village_id',b->>'village_id'))end;
  insert into app.entity_ledger(entity_type,entity_id,district,deleted_at,deletion_mutation)values(kind,id,d,case when a is null then now()end,case when a is null then mid end)
  on conflict(entity_type,entity_id)do update set district=excluded.district,deleted_at=excluded.deleted_at,deletion_mutation=excluded.deletion_mutation;
  return app.audit_commit(c,mid,rhash,'ADMIN_'||(p->>'operation'),kind,id,d,b,a,p->>'reason',jsonb_build_object('record',a));
 end if;
 raise exception 'UNKNOWN_ACTION';end $function$;

create or replace function api.execute(token_hash text, action text, payload jsonb default '{}'::jsonb, mutation_id uuid default null::uuid, request_hash text default null::text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app', 'integration', 'history'
as $function$
declare c app.accounts;r jsonb;s app.water_systems;v app.villages;d text;begin
 c=app.context(token_hash,action in('auth.me','auth.logout','auth.changePassword'));
 case action
 when 'auth.me' then r=jsonb_build_object('user',app.account_json(c));
 when 'auth.logout' then update app.sessions set revoked_at=now()where app.sessions.token_hash=execute.token_hash;r='{}';
 when 'data.bootstrap' then r=jsonb_build_object('user',app.account_json(c),'permissions',case when c.role='ADMIN' then
 '["VIEW_MANAGEMENT","UPDATE_SYSTEM","DELETE_SYSTEM","VIEW_ENTITY_HISTORY","VIEW_GLOBAL_AUDIT","MANAGE_TECHNICIANS"]'::jsonb else '["VIEW_MANAGEMENT","UPDATE_SYSTEM","DELETE_SYSTEM","VIEW_ENTITY_HISTORY"]'::jsonb end,
 'featureFlags','{"technicianDistrictScope":true,"updateWaterSystem":true,"deleteWaterSystem":true,"entityHistory":true,"technicianUserManagement":true}',
 'areas',case when c.role='ADMIN' then coalesce((select jsonb_agg(jsonb_build_object('code',ar.code,'label',ar.label,'kind',ar.kind) order by ar.sort_order) from app.areas ar),'[]'::jsonb) else '[]'::jsonb end,
 'session',jsonb_build_object('expiresAt',(select expires_at from app.sessions where app.sessions.token_hash=execute.token_hash),'idleTimeoutMinutes',30));
 when 'data.dashboard' then
  if c.role='ADMIN' then
   select snap.payload into r from integration.snapshots snap join app.authority au on au.epoch=snap.epoch and au.revision=snap.revision
   where snap.scope='PRIVATE:ADMIN' and snap.policy='PRIVATE_V1';
  end if;
  if r is null then r=app.dashboard(c);end if;
 when 'data.waterSystem' then
  select * into s from app.water_systems where system_id=payload->>'systemId';if not found then raise exception 'NOT_FOUND';end if;
  select * into v from app.villages where village_id=s.village_id;
  if not found or not app.visible_area(c,v.district,v.local_authority)then raise exception 'FORBIDDEN';end if;
  r=jsonb_build_object('system',app.system_json(s,c));
 when 'data.entityHistory' then
  select v0.* into v from app.villages v0 join app.water_systems w using(village_id) where w.system_id=payload->>'entityId';
  if found then
   if not app.visible_area(c,v.district,v.local_authority) then raise exception 'FORBIDDEN';end if;
  else
   select district into d from app.entity_ledger where entity_type='WATER_SYSTEM' and entity_id=payload->>'entityId';
   if d is null then raise exception 'FORBIDDEN';end if;
   if c.role<>'ADMIN' and not exists(select 1 from app.areas ar where ar.code=c.area_code and ar.kind='DISTRICT' and ar.district=d) then
    raise exception 'FORBIDDEN';
   end if;
  end if;
  r=app.entity_history(c,payload->>'entityId',coalesce((payload->>'limit')::int,200));
 when 'technicians.list' then
  if c.role<>'ADMIN' then raise exception 'FORBIDDEN';end if;
  select jsonb_build_object('technicians',coalesce(jsonb_agg(app.account_json(a)order by a.username),'[]'))into r from app.accounts a where a.role='TECHNICIAN';
 when 'data.updateWaterSystem','data.deleteWaterSystem','data.adminMutate' then r=app.mutate(c,action,payload,mutation_id,request_hash);
 else raise exception 'UNKNOWN_ACTION';
 end case;
 perform app.context(token_hash,action in('auth.me','auth.changePassword')) where action<>'auth.logout';
 perform app.touch(token_hash);return r;
end $function$;

create or replace function app.entity_history(c app.accounts, id text, max_rows integer)
 returns jsonb
 language sql
 stable
 set search_path to 'pg_catalog', 'app', 'history'
as $function$
select jsonb_build_object('history',coalesce(jsonb_agg(j order by dt desc),'[]'))from(select j,dt from(
 select jsonb_build_object('auditId',audit_id,'action',action,'timestamp',committed_at,'userId',actor_id,'username',username_snapshot,'role',role_snapshot,'before',app.system_history_values(before_json,c),'after',app.system_history_values(after_json,c),'changedFields',changed_fields,'reason',reason,'status','COMMITTED')j,committed_at dt
 from history.audit_events h where entity_type='WATER_SYSTEM'and entity_id=id
 and (
  c.role='ADMIN'
  or case
   when exists(select 1 from app.water_systems w join app.villages v using(village_id) where w.system_id=id) then
    exists(select 1 from app.water_systems w join app.villages v using(village_id) where w.system_id=id and app.visible_area(c,v.district,v.local_authority))
   when exists(select 1 from app.villages v where v.village_id=coalesce(h.after_json->>'village_id',h.before_json->>'village_id')) then
    exists(select 1 from app.villages v where v.village_id=coalesce(h.after_json->>'village_id',h.before_json->>'village_id') and app.visible_area(c,v.district,v.local_authority))
   else
    exists(select 1 from app.areas ar where ar.code=c.area_code and ar.kind='DISTRICT' and ar.district=h.district)
  end
 )
 union all
 select jsonb_build_object('auditId',cells->>'audit_id','action',cells->>'action','timestamp',cells->>'timestamp','userId',cells->>'user_id','username',cells->>'username_snapshot','role',cells->>'role_snapshot',
 'before',app.system_history_values(nullif(cells->>'before_json','')::jsonb,c),'after',app.system_history_values(nullif(cells->>'after_json','')::jsonb,c),'changedFields',coalesce(nullif(cells->>'changed_fields_json','')::jsonb,'[]'),'reason',cells->>'reason','status',classification), (cells->>'timestamp')::timestamptz
 from history.legacy_audit l where cells->>'entity_type'='WATER_SYSTEM'and cells->>'entity_id'=id and classification in('COMMITTED','FAILED')
 and (
  c.role='ADMIN'
  or case
   when exists(select 1 from app.water_systems w join app.villages v using(village_id) where w.system_id=id) then
    exists(select 1 from app.water_systems w join app.villages v using(village_id) where w.system_id=id and app.visible_area(c,v.district,v.local_authority))
   when exists(select 1 from app.villages v where v.village_id=coalesce((nullif(cells->>'before_json','')::jsonb)->>'village_id',(nullif(cells->>'after_json','')::jsonb)->>'village_id')) then
    exists(select 1 from app.villages v where v.village_id=coalesce((nullif(cells->>'before_json','')::jsonb)->>'village_id',(nullif(cells->>'after_json','')::jsonb)->>'village_id') and app.visible_area(c,v.district,v.local_authority))
   else
    exists(select 1 from app.areas ar where ar.code=c.area_code and ar.kind='DISTRICT' and ar.district=(select district from app.entity_ledger e where e.entity_type='WATER_SYSTEM'and e.entity_id=id))
  end
 )
)events order by dt desc limit least(max_rows,200))q $function$;

create or replace function api.intake(p jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app', 'ingest'
as $function$
declare s ingest.submissions;c app.accounts;begin
 perform 1 from app.authority for update;
 
 IF p ? 'authTokenHash' THEN
   IF p ? 'feature3GatewayVerified' THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
   c=app.context(p->>'authTokenHash');
   IF NOT app.visible_area(c,p->'data'->>'district',p->'data'->>'localAuthority') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
 ELSIF p->'feature3GatewayVerified' = 'true'::jsonb THEN
   IF coalesce(p->'raw'->>'submission_source','') <> 'WEB_APP_PLUMBING_V2' THEN
     RAISE EXCEPTION 'FORBIDDEN';
   END IF;
 ELSE
   RAISE EXCEPTION 'SESSION_INVALID';
 END IF;
 if coalesce(p->>'submissionId','') !~ '^PLB-[A-Za-z0-9_-]+$'or length(coalesce(p->>'hash',''))<>64 then raise exception 'VALIDATION_FAILED';end if;
 select * into s from ingest.submissions where submission_id=p->>'submissionId'for update;
 if found then if s.payload_hash<>p->>'hash'then raise exception 'IDEMPOTENCY_CONFLICT';end if;
 else insert into ingest.submissions(submission_id,payload_hash,raw_payload,raw_cells)values(p->>'submissionId',p->>'hash',p->'data',p->'raw')returning * into s;end if;
 return jsonb_build_object('receiptId',s.receipt_id,'rawSaved',true,'processingStatus',s.status,'processedSystemId',s.processed_system_id,'raw',s.raw_cells);end $function$;

create or replace function api.processor_commit(p jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'pg_catalog', 'public', 'app', 'ingest', 'integration'
as $function$
declare s ingest.submissions;c app.accounts;item jsonb;obj jsonb;b jsonb;a jsonb;v app.villages;w app.water_systems;mid uuid;r jsonb;ordinal int=0;id text;begin
 perform 1 from app.authority for update;
 select * into s from ingest.submissions where receipt_id=(p->>'receiptId')::uuid for update;
 if not found then raise exception 'NOT_FOUND';end if;
 
 IF p ? 'authTokenHash' THEN
   IF p ? 'feature3GatewayVerified' THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
   c=app.context(p->>'authTokenHash');
   IF NOT app.visible_area(c,s.raw_payload->>'district',s.raw_payload->>'localAuthority') THEN RAISE EXCEPTION 'FORBIDDEN'; END IF;
 ELSIF p->'feature3GatewayVerified' = 'true'::jsonb THEN
   IF coalesce(s.raw_cells->>'submission_source','') <> 'WEB_APP_PLUMBING_V2' THEN
     RAISE EXCEPTION 'FORBIDDEN';
   END IF;
 ELSE
   RAISE EXCEPTION 'SESSION_INVALID';
 END IF;
 if s.status='PROCESSED'then return jsonb_build_object('rawSaved',true,'processingStatus','PROCESSED','systemId',s.processed_system_id);end if;
 if (select revision from app.authority)<>(p->>'baseRevision')::bigint then raise exception 'CONFLICT';end if;
 if exists(select 1 from app.entity_ledger where origin_submission_id=s.submission_id and deleted_at is not null)then raise exception 'TOMBSTONED';end if;
 if p ? 'authTokenHash' then
  c=app.context(p->>'authTokenHash');
  if not app.visible_area(c,s.raw_payload->>'district',s.raw_payload->>'localAuthority')then raise exception 'FORBIDDEN';end if;
  if c.role='TECHNICIAN'and(
   exists(select 1 from jsonb_array_elements(p->'villages')x where not app.visible_area(c,x->>'district',x->>'local_authority'))
   or exists(select 1 from jsonb_array_elements(p->'villages')x join app.villages v0 on v0.village_id=x->>'village_id' where not app.visible_area(c,v0.district,v0.local_authority))
   or (
    not exists(select 1 from app.villages v0 where v0.village_id=p->'system'->>'village_id'and app.visible_area(c,v0.district,v0.local_authority))
    and not exists(select 1 from jsonb_array_elements(p->'villages')x where x->>'village_id'=p->'system'->>'village_id'and app.visible_area(c,x->>'district',x->>'local_authority'))
   )
  )then raise exception 'FORBIDDEN';end if;
 end if;
 c.actor_id='SYSTEM-PROCESSOR';c.username='processor';c.role='ADMIN';
 -- Each member is a source-derived complete row, not an arbitrary public JSON patch.
 for item in select * from jsonb_array_elements(p->'villages')loop
  id=item->>'village_id';select to_jsonb(t)into b from app.villages t where village_id=id for update;
  if exists(select 1 from app.entity_ledger where entity_type='VILLAGE'and entity_id=id and deleted_at is not null)then raise exception 'TOMBSTONED';end if;
  obj=item;
  select * into v from jsonb_populate_record(null::app.villages,obj);
  v.record_version=coalesce((b->>'record_version')::bigint,0)+1;
  perform app.upsert_row('villages','village_id',to_jsonb(v));
  insert into app.entity_ledger(entity_type,entity_id,district)values('VILLAGE',id,v.district)on conflict(entity_type,entity_id)do nothing;
  mid=md5(s.receipt_id::text||':v:'||id)::uuid;
  r=app.audit_commit(c,mid,s.payload_hash,'PROCESSOR_VILLAGE','VILLAGE',id,v.district,b,to_jsonb(v),'',jsonb_build_object('villageId',id));
 end loop;
 obj=p->'system';id=obj->>'system_id';
 if exists(select 1 from app.entity_ledger where entity_type='WATER_SYSTEM'and entity_id=id)or exists(select 1 from app.water_systems where system_id=id)then raise exception 'CONFLICT';end if;
 select * into w from jsonb_populate_record(null::app.water_systems,obj);w.record_version=1;
 insert into app.water_systems select w.*;
 insert into app.entity_ledger(entity_type,entity_id,origin_submission_id,district)select 'WATER_SYSTEM',id,s.submission_id,district from app.villages where village_id=w.village_id;
 update ingest.submissions set status='PROCESSED',processed_village_id=w.village_id,processed_system_id=id,processed_at=now(),processor_version='PLUMBING_PROCESSOR_V2_DB1',
  raw_cells=raw_cells||(p->'processingFields'),attempts=attempts+1,error_code=null where receipt_id=s.receipt_id;
 mid=md5(s.receipt_id::text||':s')::uuid;
 r=app.audit_commit(c,mid,s.payload_hash,'PROCESSOR_SYSTEM','WATER_SYSTEM',id,(select district from app.villages where village_id=w.village_id),null,to_jsonb(w),'',
 jsonb_build_object('rawSaved',true,'processingStatus','PROCESSED','systemId',id,'villageId',w.village_id,'receiptId',s.receipt_id));return r;
end $function$;

-- 10. Enforce constraint: any ACTIVE technician account must have area_code after legacy accounts are disabled.
-- First disable legacy technician accounts that lack area_code, revoke their open sessions, and write one audit event per account.
do $$
declare c app.accounts; a app.accounts; b jsonb; mid uuid;
begin
 perform 1 from app.authority where singleton is true for update;
 if exists(select 1 from app.accounts where role='TECHNICIAN' and area_code is null and status<>'DISABLED') then
  select x.* into c from app.accounts x join app.identities i using(actor_id)
   where x.role='ADMIN' and x.status='ACTIVE' order by x.actor_id limit 1;
  if not found then raise exception 'VWS_POLICY_AUDIT_ADMIN_REQUIRED';end if;
  for a in select * from app.accounts where role='TECHNICIAN' and area_code is null and status<>'DISABLED' order by actor_id for update loop
   b=to_jsonb(a)-'login_identity';mid=gen_random_uuid();
   update app.accounts set status='DISABLED',record_version=record_version+1,entitlement_version=entitlement_version+1,updated_at=now()
    where actor_id=a.actor_id returning * into a;
   update app.sessions set revoked_at=now() where actor_id=a.actor_id and revoked_at is null;
   perform app.audit_commit(c,mid,encode(extensions.digest('TECHNICIAN_AREA_SCOPE_DISABLE:'||a.actor_id,'sha256'),'hex'),
    'ACCOUNT_AREA_SCOPE_DISABLED','USER',a.actor_id,a.district,b,to_jsonb(a)-'login_identity',
    'Disable legacy district-only technician account; area-code scope migration',jsonb_build_object('userId',a.actor_id));
  end loop;
 end if;
end $$;

do $$ begin
 if not exists(select 1 from pg_constraint where conname='accounts_active_technician_area_required') then
  alter table app.accounts add constraint accounts_active_technician_area_required
   check(role<>'TECHNICIAN' or status<>'ACTIVE' or area_code is not null);
 end if;
end $$;

commit;
