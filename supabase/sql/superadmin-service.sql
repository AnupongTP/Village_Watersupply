-- Additive, idempotent migration: Superadmin service account, replay nonces, area-safe forced-change removal,
-- shared account lifecycle internals, and service-role-only api.sa_* entry points.
begin;

-- 1. Precondition check: technician-area-scope baseline must already be installed.
do $$ begin
  if to_regprocedure('app.account_json(app.accounts)') is null
    or to_regprocedure('app.context(text,boolean)') is null
    or to_regprocedure('api.auth_job_begin(text,text,jsonb,uuid,text,text)') is null
    or to_regprocedure('api.auth_job_finish(text,uuid,uuid,uuid,text)') is null
    or to_regprocedure('api.account_mutate(text,text,jsonb,uuid,text)') is null
    or to_regclass('app.areas') is null then
    raise exception 'VWS_AREA_SCOPE_REQUIRED';
  end if;
end $$;

-- 2. Non-login service account row (auth_user_id IS NULL + .invalid identity -> can never authenticate).
insert into app.identities(actor_id, auth_user_id, retired_at)
values('SVC-SUPERADMIN', null, null)
on conflict (actor_id) do update
  set auth_user_id = null, retired_at = null;

insert into app.accounts(actor_id, username, display_name, role, status, district, area_code, login_identity, must_change_password)
values('SVC-SUPERADMIN', '__svc_superadmin__', 'Superadmin Service', 'ADMIN', 'ACTIVE', null, null, 'svc-superadmin@disabled.invalid', false)
on conflict (actor_id) do update
  set role = 'ADMIN', status = 'ACTIVE', must_change_password = false;

-- Guard login_identity so the service account never yields an auth identity.
create or replace function api.login_identity(username text)
  returns jsonb
  language sql
  security definer
  set search_path = pg_catalog, public, app
as $function$
  select jsonb_build_object('identity', a.login_identity, 'authId', i.auth_user_id)
  from app.accounts a
  join app.identities i using(actor_id)
  where a.username_normalized = lower(btrim(login_identity.username))
    and a.status = 'ACTIVE'
    and a.actor_id <> 'SVC-SUPERADMIN'
    and i.auth_user_id is not null;
$function$;

-- 3. Replay-protection nonce store for signed superadmin calls.
create table if not exists integration.sa_nonces(
  nonce text primary key,
  expires_at timestamptz not null
);
alter table integration.sa_nonces enable row level security;
do $$ begin
  if not exists(select 1 from pg_policies where schemaname = 'integration' and tablename = 'sa_nonces' and policyname = 'executor_only') then
    create policy executor_only on integration.sa_nonces to vws_executor using(true) with check(true);
  end if;
end $$;
grant select, insert, update, delete on integration.sa_nonces to vws_executor;
revoke all on integration.sa_nonces from public, anon, authenticated;

-- 4. Keep areaCode / areaLabel / ACCOUNT_AREA_REQUIRED while disabling forced password changes.
create or replace function app.account_json(a app.accounts)
  returns jsonb
  language sql
  stable
  set search_path to 'pg_catalog', 'public', 'app'
as $function$
  select jsonb_build_object(
    'userId', a.actor_id,
    'username', a.username,
    'displayName', a.display_name,
    'role', a.role,
    'status', a.status,
    'district', a.district,
    'areaCode', a.area_code,
    'areaLabel', (select ar.label from app.areas ar where ar.code = a.area_code),
    'mustChangePassword', false,
    'recordVersion', app.version(to_jsonb(a)),
    'lastLoginAt', a.last_login_at
  )
$function$;

create or replace function app.context(t text, allow_password boolean default false)
  returns app.accounts
  language plpgsql
  set search_path to 'pg_catalog', 'public', 'app'
as $function$
declare
  s app.sessions;
  a app.accounts;
begin
  perform 1 from app.authority for update;
  select * into s from app.sessions where token_hash = t for update;
  if not found then raise exception 'SESSION_INVALID'; end if;
  if s.revoked_at is not null then raise exception 'SESSION_REVOKED'; end if;
  if s.expires_at <= clock_timestamp() then raise exception 'SESSION_EXPIRED'; end if;
  if s.last_activity_at < clock_timestamp() - interval '30 minutes' then raise exception 'SESSION_IDLE_EXPIRED'; end if;
  select a0.* into a
  from app.accounts a0
  join app.identities i using(actor_id)
  where a0.actor_id = s.actor_id
    and a0.actor_id <> 'SVC-SUPERADMIN'
    and history.vws_auth_session_exists(s.auth_session_id, i.auth_user_id)
  for update of a0;
  if not found then raise exception 'AUTH_ACCOUNT_DELETED'; end if;
  if a.status <> 'ACTIVE' then raise exception 'AUTH_ACCOUNT_DISABLED'; end if;
  if s.auth_epoch <> a.entitlement_version then raise exception 'SESSION_REVOKED'; end if;
  if a.role = 'TECHNICIAN' and coalesce(a.district, '') = '' then raise exception 'ACCOUNT_DISTRICT_REQUIRED'; end if;
  if a.role = 'TECHNICIAN' and coalesce(a.area_code, '') = '' then raise exception 'ACCOUNT_AREA_REQUIRED'; end if;
  return a;
end
$function$;

-- Clear existing must_change_password flags once, audited under SVC-SUPERADMIN.
do $$
declare
  c app.accounts;
  a app.accounts;
  b jsonb;
  mid uuid;
begin
  perform 1 from app.authority where singleton is true for update;
  if exists(select 1 from app.accounts where must_change_password) then
    select * into c from app.accounts where actor_id = 'SVC-SUPERADMIN' and status = 'ACTIVE';
    if not found then raise exception 'VWS_SA_ACTOR_REQUIRED'; end if;
    for a in select * from app.accounts where must_change_password order by actor_id for update loop
      b := to_jsonb(a) - 'login_identity';
      mid := gen_random_uuid();
      update app.accounts
      set must_change_password = false, record_version = record_version + 1, updated_at = now()
      where actor_id = a.actor_id
      returning * into a;
      perform app.audit_commit(
        c, mid,
        encode(extensions.digest('SA_DISABLE_FORCED_PASSWORD_CHANGE:' || a.actor_id, 'sha256'), 'hex'),
        'ACCOUNT_PASSWORD_POLICY_CHANGED', 'USER', a.actor_id, a.district,
        b, to_jsonb(a) - 'login_identity',
        'superadmin:migration', jsonb_build_object('userId', a.actor_id)
      );
    end loop;
  end if;
end $$;

-- 5. Shared internal helpers (app.* — revoked from public/anon/authenticated/service_role).
create or replace function app.sa_actor_note(actor jsonb)
  returns text
  language sql
  immutable
as $function$
  select 'superadmin:' || coalesce(nullif(btrim(actor->>'name'), ''), 'ผู้ดูแลระบบ')
    || case
      when nullif(btrim(actor->>'maskedLineId'), '') is not null
        then ' (' || btrim(actor->>'maskedLineId') || ')'
      else ''
    end;
$function$;

create or replace function app.sa_service_actor()
  returns app.accounts
  language plpgsql
  stable
  set search_path to 'pg_catalog', 'app'
as $function$
declare
  c app.accounts;
begin
  select * into c from app.accounts where actor_id = 'SVC-SUPERADMIN' and role = 'ADMIN' and status = 'ACTIVE';
  if not found then raise exception 'FORBIDDEN'; end if;
  return c;
end
$function$;

create or replace function app.account_job_begin_core(
  c app.accounts,
  tok text,
  act text,
  p jsonb,
  mid uuid,
  rhash text,
  cipher text,
  allow_admin_target boolean default false
)
  returns jsonb
  language plpgsql
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  a app.accounts;
  j integration.auth_jobs;
  req jsonb;
  ident text;
  pending_job integration.auth_jobs;
  expected_ver text;
  target_role text;
begin
  if act not in ('technicians.create', 'technicians.resetPassword', 'auth.changePassword')
    or mid is null or length(coalesce(rhash, '')) <> 64 then
    raise exception 'VALIDATION_FAILED';
  end if;
  select * into j from integration.auth_jobs where job_id = mid;
  if found then
    if j.request_hash <> rhash or j.actor_id <> c.actor_id then raise exception 'IDEMPOTENCY_CONFLICT'; end if;
    return jsonb_build_object('jobId', j.job_id, 'state', j.state, 'result', j.result);
  end if;

  req := coalesce(p, '{}'::jsonb);
  if act = 'technicians.create' then
    if nullif(btrim(req->>'username'), '') is null or nullif(btrim(req->>'displayName'), '') is null then
      raise exception 'VALIDATION_FAILED';
    end if;
    if c.actor_id = 'SVC-SUPERADMIN' then
      target_role := upper(btrim(coalesce(nullif(btrim(req->>'role'), ''), 'TECHNICIAN')));
      if target_role not in ('TECHNICIAN', 'ADMIN') then
        raise exception 'VALIDATION_FAILED';
      end if;
      if target_role = 'ADMIN' then
        req := (req - 'areaCode') || jsonb_build_object('role', 'ADMIN');
      else
        if nullif(btrim(req->>'areaCode'), '') is null
          or not exists(select 1 from app.areas where code = req->>'areaCode') then
          raise exception 'ACCOUNT_AREA_REQUIRED';
        end if;
        req := req || jsonb_build_object('role', 'TECHNICIAN');
      end if;
    else
      req := req - 'role';
      if nullif(btrim(req->>'areaCode'), '') is null
        or not exists(select 1 from app.areas where code = req->>'areaCode') then
        raise exception 'VALIDATION_FAILED';
      end if;
    end if;
    if exists(select 1 from app.accounts where username_normalized = lower(btrim(req->>'username'))) then
      raise exception 'USERNAME_IN_USE';
    end if;
    select * into pending_job
    from integration.auth_jobs j0
    where j0.action = 'technicians.create'
      and j0.state <> 'COMMITTED'
      and lower(btrim(j0.request->>'username')) = lower(btrim(req->>'username'))
    order by j0.created_at
    limit 1;
    if found then
      if pending_job.actor_id <> c.actor_id or pending_job.request_hash <> rhash then
        raise exception 'AUTH_JOB_PENDING';
      end if;
      return jsonb_build_object('jobId', pending_job.job_id, 'state', pending_job.state, 'result', pending_job.result);
    end if;
    ident := 'vws-' || mid::text || '@' || coalesce(req->>'identityDomain', '');
    if ident !~ '^[a-z0-9@.\-]+$' or position('@' in ident) = 0 then
      raise exception 'VALIDATION_FAILED';
    end if;
  else
    select * into a
    from app.accounts
    where actor_id = case when act = 'auth.changePassword' then c.actor_id else req->>'userId' end
    for update;
    if not found then raise exception 'NOT_FOUND'; end if;
    if a.actor_id = 'SVC-SUPERADMIN' then raise exception 'FORBIDDEN'; end if;
    if act <> 'auth.changePassword' and not allow_admin_target and a.role <> 'TECHNICIAN' then
      raise exception 'NOT_FOUND';
    end if;
    expected_ver := coalesce(req->>'expectedVersion', req->>'approvedVersion');
    if act <> 'auth.changePassword' and app.version(to_jsonb(a)) is distinct from expected_ver then
      raise exception 'CONFLICT';
    end if;
    req := req || jsonb_build_object('userId', a.actor_id, 'approvedVersion', a.record_version);
    ident := a.login_identity;
    if act = 'technicians.resetPassword' then
      update app.accounts
      set status = 'RESET_PENDING', entitlement_version = entitlement_version + 1
      where actor_id = a.actor_id;
      update app.sessions set revoked_at = now() where actor_id = a.actor_id;
    end if;
  end if;

  insert into integration.auth_jobs(job_id, request_hash, actor_id, token_hash, action, request, credential_cipher, provider_identity, target_auth_id)
  values(mid, rhash, c.actor_id, coalesce(tok, 'SA-' || mid::text), act, req, cipher, ident, (select auth_user_id from app.identities where actor_id = a.actor_id));
  return jsonb_build_object('jobId', mid, 'state', 'PENDING');
end
$function$;

create or replace function app.account_job_finish_core(
  c app.accounts,
  mid uuid,
  auth_id uuid,
  session_id uuid default null,
  new_cipher text default null,
  caller_token text default null,
  audit_reason text default ''
)
  returns jsonb
  language plpgsql
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  a app.accounts;
  j integration.auth_jobs;
  b jsonb;
  r jsonb;
  actor text;
  ar app.areas;
  target_role text;
begin
  select * into j from integration.auth_jobs where job_id = mid for update;
  if not found or j.actor_id <> c.actor_id then raise exception 'FORBIDDEN'; end if;
  if j.state = 'COMMITTED' then return j.result; end if;
  if not history.vws_auth_identity_matches(auth_id, j.provider_identity) then
    raise exception 'AUTH_PROVIDER_MISMATCH';
  end if;

  if j.action = 'technicians.create' then
    target_role := case
      when c.actor_id = 'SVC-SUPERADMIN' and j.request->>'role' = 'ADMIN' then 'ADMIN'
      else 'TECHNICIAN'
    end;
    actor := 'USR-' || gen_random_uuid()::text;
    if target_role = 'ADMIN' then
      insert into app.identities(actor_id, auth_user_id) values(actor, auth_id);
      insert into app.accounts(actor_id, username, display_name, role, district, area_code, login_identity, must_change_password)
      values(actor, btrim(j.request->>'username'), btrim(j.request->>'displayName'), 'ADMIN', null, null, j.provider_identity, false)
      returning * into a;
    else
      select * into ar from app.areas where code = j.request->>'areaCode';
      if not found then
        if c.actor_id = 'SVC-SUPERADMIN' then
          raise exception 'ACCOUNT_AREA_REQUIRED';
        end if;
        raise exception 'VALIDATION_FAILED';
      end if;
      insert into app.identities(actor_id, auth_user_id) values(actor, auth_id);
      insert into app.accounts(actor_id, username, display_name, role, district, area_code, login_identity, must_change_password)
      values(actor, btrim(j.request->>'username'), btrim(j.request->>'displayName'), 'TECHNICIAN', ar.district, ar.code, j.provider_identity, false)
      returning * into a;
    end if;
  else
    select * into a from app.accounts where actor_id = j.request->>'userId' for update;
    if not found or a.record_version <> (j.request->>'approvedVersion')::bigint then raise exception 'CONFLICT'; end if;
    if a.actor_id = 'SVC-SUPERADMIN' then raise exception 'FORBIDDEN'; end if;
    b := to_jsonb(a) - 'login_identity';
    update app.accounts
    set status = 'ACTIVE', must_change_password = false, record_version = record_version + 1,
        entitlement_version = entitlement_version + 1, updated_at = now()
    where actor_id = a.actor_id
    returning * into a;
    update app.sessions set revoked_at = now() where actor_id = a.actor_id;
    if j.action = 'auth.changePassword' and caller_token is not null then
      if not history.vws_auth_session_exists(session_id, auth_id) then raise exception 'SESSION_INVALID'; end if;
      update app.sessions
      set revoked_at = null, auth_session_id = session_id, auth_cipher = new_cipher,
          auth_epoch = a.entitlement_version, last_activity_at = now()
      where token_hash = caller_token;
    end if;
  end if;

  r := app.audit_commit(
    c, mid, j.request_hash,
    case
      when j.action = 'technicians.create' then
        case when a.role = 'ADMIN' then 'ADMIN_CREATE' else 'TECHNICIAN_CREATE' end
      when j.action = 'auth.changePassword' then 'USER_PASSWORD_CHANGE'
      else 'TECHNICIAN_RESET_PASSWORD'
    end,
    'USER', a.actor_id, a.district,
    b, to_jsonb(a) - 'login_identity',
    coalesce(audit_reason, ''),
    jsonb_build_object('user', app.account_json(a))
  );
  update integration.auth_jobs
  set state = 'COMMITTED', result = r, credential_cipher = null, target_auth_id = auth_id, error_code = null
  where job_id = mid;
  return r;
end
$function$;

create or replace function app.account_mutate_core(
  c app.accounts,
  act text,
  p jsonb,
  mid uuid,
  rhash text,
  audit_reason text default null
)
  returns jsonb
  language plpgsql
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  a app.accounts;
  b jsonb;
  r jsonb;
  prev integration.mutations;
  ar app.areas;
begin
  select * into prev from integration.mutations where mutation_id = mid;
  if found then
    if prev.actor_id <> c.actor_id or prev.request_hash <> rhash then raise exception 'IDEMPOTENCY_CONFLICT'; end if;
    return prev.result;
  end if;
  if mid is null or length(coalesce(rhash, '')) <> 64 then raise exception 'IDEMPOTENCY_REQUIRED'; end if;

  select * into a from app.accounts where actor_id = p->>'userId' for update;
  if not found then raise exception 'NOT_FOUND'; end if;
  if a.actor_id = 'SVC-SUPERADMIN' then raise exception 'FORBIDDEN'; end if;
  if a.role = 'ADMIN' then
    if c.actor_id = 'SVC-SUPERADMIN' and act in ('technicians.enable', 'technicians.disable') then
      raise exception 'FORBIDDEN';
    end if;
    raise exception 'NOT_FOUND';
  end if;

  if app.version(to_jsonb(a)) is distinct from p->>'expectedVersion' then raise exception 'CONFLICT'; end if;
  b := to_jsonb(a);

  if act = 'technicians.update' then
    select * into ar from app.areas where code = p->>'areaCode';
    if nullif(btrim(p->>'username'), '') is null or nullif(btrim(p->>'displayName'), '') is null or not found then
      raise exception 'VALIDATION_FAILED';
    end if;
    update app.accounts
    set username = btrim(p->>'username'), display_name = btrim(p->>'displayName'),
        district = ar.district, area_code = ar.code,
        record_version = record_version + 1, entitlement_version = entitlement_version + 1, updated_at = now()
    where actor_id = a.actor_id
    returning * into a;
  elsif act in ('technicians.enable', 'technicians.disable') then
    if act = 'technicians.enable' and coalesce(a.area_code, '') = '' then raise exception 'ACCOUNT_AREA_REQUIRED'; end if;
    update app.accounts
    set status = case when act = 'technicians.enable' then 'ACTIVE' else 'DISABLED' end,
        record_version = record_version + 1, entitlement_version = entitlement_version + 1, updated_at = now()
    where actor_id = a.actor_id
    returning * into a;
  elsif act = 'technicians.delete' then
    if nullif(btrim(p->>'reason'), '') is null then raise exception 'VALIDATION_FAILED'; end if;
    update app.identities set retired_at = now() where actor_id = a.actor_id;
    insert into app.entity_ledger(entity_type, entity_id, deleted_at, deletion_mutation, district)
    values('USER', a.actor_id, now(), mid, a.district);
    delete from app.accounts where actor_id = a.actor_id;
    insert into integration.auth_jobs(job_id, request_hash, actor_id, token_hash, action, request, target_auth_id)
    select mid, rhash, c.actor_id, coalesce(p->>'tokenHash', 'SA-' || mid::text), 'AUTH_DELETE',
           jsonb_build_object('userId', a.actor_id), auth_user_id
    from app.identities where actor_id = a.actor_id;
  else
    raise exception 'UNKNOWN_ACTION';
  end if;

  update app.sessions set revoked_at = now() where actor_id = a.actor_id;
  r := app.audit_commit(
    c, mid, rhash,
    case act
      when 'technicians.update' then 'TECHNICIAN_UPDATE'
      when 'technicians.enable' then 'TECHNICIAN_ENABLE'
      when 'technicians.disable' then 'TECHNICIAN_DISABLE'
      else 'TECHNICIAN_DELETE'
    end,
    'USER', a.actor_id, a.district,
    b - 'login_identity',
    case when act = 'technicians.delete' then null else to_jsonb(a) - 'login_identity' end,
    coalesce(audit_reason, p->>'reason'),
    jsonb_build_object(
      'user', case when act = 'technicians.delete' then null else app.account_json(a) end,
      'deleted', act = 'technicians.delete',
      'authCleanupPending', act = 'technicians.delete'
    )
  );
  return r;
end
$function$;

-- 6. Rewire existing interactive API functions to the shared helpers (behaviour unchanged).
create or replace function api.auth_job_begin(t text, act text, p jsonb, mid uuid, rhash text, cipher text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  res jsonb;
begin
  c := app.context(t, act = 'auth.changePassword');
  if act <> 'auth.changePassword' and c.role <> 'ADMIN' then raise exception 'FORBIDDEN'; end if;
  res := app.account_job_begin_core(c, t, act, p, mid, rhash, cipher, false);
  perform app.touch(t);
  return res;
end
$function$;

create or replace function api.auth_job_finish(t text, mid uuid, auth_id uuid, session_id uuid default null::uuid, new_cipher text default null::text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  j integration.auth_jobs;
begin
  c := app.context(t, true);
  select * into j from integration.auth_jobs where job_id = mid;
  if not found or j.actor_id <> c.actor_id then raise exception 'FORBIDDEN'; end if;
  if j.action <> 'auth.changePassword' and c.role <> 'ADMIN' then raise exception 'FORBIDDEN'; end if;
  return app.account_job_finish_core(c, mid, auth_id, session_id, new_cipher, t, '');
end
$function$;

create or replace function api.account_mutate(t text, act text, p jsonb, mid uuid, rhash text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  res jsonb;
begin
  c := app.context(t);
  if c.role <> 'ADMIN' then raise exception 'FORBIDDEN'; end if;
  res := app.account_mutate_core(c, act, coalesce(p, '{}'::jsonb) || jsonb_build_object('tokenHash', t), mid, rhash, null);
  perform app.touch(t);
  return res;
end
$function$;

-- 7. Service-role-only superadmin API functions (never callable without edge-function HMAC auth).
create or replace function api.sa_nonce_use(nonce text, ttl_seconds int)
  returns boolean
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'integration'
as $function$
#variable_conflict use_column
declare
  n_clean text := btrim(coalesce(sa_nonce_use.nonce, ''));
  inserted_nonce text;
begin
  if n_clean = '' then return false; end if;
  delete from integration.sa_nonces where expires_at <= clock_timestamp();
  insert into integration.sa_nonces(nonce, expires_at)
  values(n_clean, clock_timestamp() + make_interval(secs => greatest(1, coalesce(ttl_seconds, 600))))
  on conflict (nonce) do nothing
  returning sa_nonces.nonce into inserted_nonce;
  return inserted_nonce is not null;
end
$function$;

create or replace function api.sa_accounts_list()
  returns jsonb
  language sql
  stable
  security definer
  set search_path to 'pg_catalog', 'public', 'app'
as $function$
  select jsonb_build_object(
    'accounts',
    coalesce((
      select jsonb_agg(app.account_json(a) order by a.username)
      from app.accounts a
      where a.actor_id <> 'SVC-SUPERADMIN'
    ), '[]'::jsonb),
    'areas',
    coalesce((
      select jsonb_agg(jsonb_build_object('code', ar.code, 'label', ar.label) order by ar.sort_order)
      from app.areas ar
    ), '[]'::jsonb)
  );
$function$;

create or replace function api.sa_account_create_begin(p jsonb, actor jsonb, mid uuid, rhash text, cipher text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  return app.account_job_begin_core(c, null, 'technicians.create', p, mid, rhash, cipher, false);
end
$function$;

create or replace function api.sa_account_reset_begin(p jsonb, actor jsonb, mid uuid, rhash text, cipher text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  return app.account_job_begin_core(c, null, 'technicians.resetPassword', p, mid, rhash, cipher, true);
end
$function$;

create or replace function api.sa_auth_job_state(mid uuid)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration', 'history'
as $function$
declare
  c app.accounts;
  j integration.auth_jobs;
begin
  c := app.sa_service_actor();
  select * into j from integration.auth_jobs where job_id = mid;
  if not found or j.actor_id <> c.actor_id then raise exception 'FORBIDDEN'; end if;
  return to_jsonb(j) || jsonb_build_object(
    'target_auth_id',
    coalesce(j.target_auth_id, history.vws_auth_id_for_identity(j.provider_identity))
  );
end
$function$;

create or replace function api.sa_auth_job_finish(mid uuid, auth_id uuid, actor jsonb default '{}'::jsonb)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  return app.account_job_finish_core(c, mid, auth_id, null, null, null, app.sa_actor_note(actor));
end
$function$;

create or replace function api.sa_auth_job_fail(mid uuid, code text)
  returns void
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
begin
  c := app.sa_service_actor();
  update integration.auth_jobs
  set error_code = code, state = 'RETRY_REQUIRED'
  where job_id = mid and actor_id = c.actor_id and state <> 'COMMITTED';
end
$function$;

create or replace function api.sa_account_set_status(p jsonb, actor jsonb, mid uuid, rhash text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  act text;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  act := case p->>'status'
    when 'ACTIVE' then 'technicians.enable'
    when 'DISABLED' then 'technicians.disable'
    else null
  end;
  if act is null then raise exception 'VALIDATION_FAILED'; end if;
  return app.account_mutate_core(c, act, p, mid, rhash, app.sa_actor_note(actor));
end
$function$;

-- 7b. DE channel functions (TECHNICIAN-only writes; service_role only).
create or replace function app.de_actor_note(actor jsonb)
  returns text
  language sql
  immutable
as $function$
  select 'DE:' || coalesce(nullif(btrim(actor->>'username'), ''), 'admin');
$function$;

create or replace function api.de_auth_profile(username text)
  returns jsonb
  language sql
  stable
  security definer
  set search_path to 'pg_catalog', 'public', 'app'
as $function$
  select jsonb_build_object(
    'userId', a.actor_id,
    'username', a.username,
    'displayName', a.display_name,
    'role', a.role,
    'areaCode', a.area_code,
    'status', a.status,
    'identity', a.login_identity,
    'authId', i.auth_user_id
  )
  from app.accounts a
  join app.identities i using(actor_id)
  where a.username_normalized = lower(btrim(de_auth_profile.username))
    and a.actor_id <> 'SVC-SUPERADMIN'
    and i.auth_user_id is not null;
$function$;

create or replace function api.de_accounts_list()
  returns jsonb
  language sql
  stable
  security definer
  set search_path to 'pg_catalog', 'public', 'app'
as $function$
  select jsonb_build_object(
    'accounts',
    coalesce((
      select jsonb_agg(app.account_json(a) || jsonb_build_object('createdAt', a.created_at) order by a.username)
      from app.accounts a
      where a.actor_id <> 'SVC-SUPERADMIN'
    ), '[]'::jsonb),
    'areas',
    coalesce((
      select jsonb_agg(jsonb_build_object('code', ar.code, 'name', ar.label, 'label', ar.label) order by ar.sort_order)
      from app.areas ar
    ), '[]'::jsonb)
  );
$function$;

create or replace function api.de_account_create_begin(p jsonb, actor jsonb, mid uuid, rhash text, cipher text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  forced_p jsonb;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  forced_p := coalesce(p, '{}'::jsonb) || jsonb_build_object('role', 'TECHNICIAN');
  return app.account_job_begin_core(c, null, 'technicians.create', forced_p, mid, rhash, cipher, false);
end
$function$;

create or replace function api.de_account_reset_begin(p jsonb, actor jsonb, mid uuid, rhash text, cipher text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  target_role text;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  select role into target_role from app.accounts where actor_id = p->>'userId';
  if found and (p->>'userId' = 'SVC-SUPERADMIN' or target_role <> 'TECHNICIAN') then
    raise exception 'FORBIDDEN';
  end if;
  return app.account_job_begin_core(c, null, 'technicians.resetPassword', p, mid, rhash, cipher, false);
end
$function$;

create or replace function api.de_auth_job_finish(mid uuid, auth_id uuid, actor jsonb default '{}'::jsonb)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  return app.account_job_finish_core(c, mid, auth_id, null, null, null, app.de_actor_note(actor));
end
$function$;

create or replace function api.de_account_set_status(p jsonb, actor jsonb, mid uuid, rhash text)
  returns jsonb
  language plpgsql
  security definer
  set search_path to 'pg_catalog', 'public', 'app', 'integration'
as $function$
declare
  c app.accounts;
  target_role text;
  act text;
begin
  perform 1 from app.authority for update;
  c := app.sa_service_actor();
  select role into target_role from app.accounts where actor_id = p->>'userId';
  if found and (p->>'userId' = 'SVC-SUPERADMIN' or target_role <> 'TECHNICIAN') then
    raise exception 'FORBIDDEN';
  end if;
  act := case p->>'status'
    when 'ACTIVE' then 'technicians.enable'
    when 'DISABLED' then 'technicians.disable'
    else null
  end;
  if act is null then raise exception 'VALIDATION_FAILED'; end if;
  return app.account_mutate_core(c, act, p, mid, rhash, app.de_actor_note(actor));
end
$function$;

-- 8. Transfer function ownership to vws_executor and enforce ACLs.
do $$
declare
  needs_app_create boolean := not has_schema_privilege('vws_executor', 'app', 'CREATE');
  needs_api_create boolean := not has_schema_privilege('vws_executor', 'api', 'CREATE');
  f record;
begin
  if needs_app_create then
    grant create on schema app to vws_executor;
  end if;
  if needs_api_create then
    grant create on schema api to vws_executor;
  end if;
  for f in
    select p.oid::regprocedure as sig, n.nspname
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('app', 'api')
      -- Only the functions this migration creates. Replaced existing functions keep their
      -- owner and ACL (CREATE OR REPLACE preserves both); never touch unrelated functions.
      and p.proname in (
        'sa_actor_note', 'sa_service_actor',
        'account_job_begin_core', 'account_job_finish_core', 'account_mutate_core',
        'sa_nonce_use', 'sa_accounts_list', 'sa_account_create_begin', 'sa_account_reset_begin',
        'sa_auth_job_state', 'sa_auth_job_finish', 'sa_auth_job_fail', 'sa_account_set_status',
        'de_actor_note', 'de_auth_profile', 'de_accounts_list',
        'de_account_create_begin', 'de_account_reset_begin', 'de_auth_job_finish', 'de_account_set_status'
      )
  loop
    execute format('alter function %s owner to vws_executor', f.sig);
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.nspname = 'api' then
      execute format('grant execute on function %s to service_role', f.sig);
    end if;
  end loop;
  if needs_app_create then
    revoke create on schema app from vws_executor;
  end if;
  if needs_api_create then
    revoke create on schema api from vws_executor;
  end if;
end $$;

commit;
