-- Noventra Phases 3–5 — secure upload integration
-- Private Supabase Storage, authenticated upload registration, workflow claim/completion and UI context.

begin;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'noventra-compliance-files',
  'noventra-compliance-files',
  false,
  26214400,
  array[
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'image/png','image/jpeg','text/plain'
  ]
)
on conflict (id) do update
set public=false,
    file_size_limit=excluded.file_size_limit,
    allowed_mime_types=excluded.allowed_mime_types;

create table if not exists public.secure_upload_jobs (
  id uuid primary key default gen_random_uuid(),
  module_key text not null,
  bucket_id text not null default 'noventra-compliance-files',
  storage_path text not null,
  file_name text not null,
  mime_type text,
  size_bytes bigint,
  title text,
  target_entity_type text,
  target_entity_id uuid,
  status text not null default 'uploaded',
  workflow_result jsonb not null default '{}'::jsonb,
  error_message text,
  metadata jsonb not null default '{}'::jsonb,
  uploaded_by uuid not null,
  uploaded_at timestamptz not null default now(),
  claimed_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique(bucket_id,storage_path),
  check (module_key in ('regulatory','internal','evidence')),
  check (status in ('uploaded','processing','completed','failed'))
);

create index if not exists secure_upload_jobs_queue_idx
  on public.secure_upload_jobs(status,module_key,uploaded_at);

alter table public.secure_upload_jobs enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='noventra_upload_insert_own') then
    create policy noventra_upload_insert_own on storage.objects
      for insert to authenticated
      with check (
        bucket_id='noventra-compliance-files'
        and (storage.foldername(name))[1]=auth.uid()::text
      );
  end if;
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='noventra_upload_select_own') then
    create policy noventra_upload_select_own on storage.objects
      for select to authenticated
      using (
        bucket_id='noventra-compliance-files'
        and (storage.foldername(name))[1]=auth.uid()::text
      );
  end if;
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='noventra_upload_delete_own') then
    create policy noventra_upload_delete_own on storage.objects
      for delete to authenticated
      using (
        bucket_id='noventra-compliance-files'
        and (storage.foldername(name))[1]=auth.uid()::text
      );
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='secure_upload_jobs' and policyname='noventra_upload_jobs_select_own') then
    create policy noventra_upload_jobs_select_own on public.secure_upload_jobs
      for select to authenticated using (uploaded_by=auth.uid());
  end if;
end $$;

create or replace function public.register_secure_upload_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public,storage
as $$
declare
  v_user uuid:=auth.uid();
  v_module text:=lower(coalesce(nullif(trim(p_payload->>'module_key'),''),''));
  v_path text:=nullif(trim(p_payload->>'storage_path'),'');
  v_file text:=nullif(trim(p_payload->>'file_name'),'');
  v_target uuid:=nullif(p_payload->>'target_entity_id','')::uuid;
  v_job public.secure_upload_jobs%rowtype;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  if v_module not in ('regulatory','internal','evidence') then raise exception 'Invalid upload module'; end if;
  if v_path is null or split_part(v_path,'/',1)<>v_user::text then raise exception 'Storage path must belong to the authenticated user'; end if;
  if v_file is null then raise exception 'File name is required'; end if;
  if not exists(select 1 from storage.objects where bucket_id='noventra-compliance-files' and name=v_path) then
    raise exception 'Uploaded storage object was not found';
  end if;
  if v_module='evidence' then
    if v_target is null then raise exception 'A remediation action is required for evidence'; end if;
    if not exists(select 1 from public.remediation_actions where id=v_target and status<>'closed') then
      raise exception 'The remediation action is unavailable or closed';
    end if;
  end if;

  insert into public.secure_upload_jobs(
    module_key,storage_path,file_name,mime_type,size_bytes,title,
    target_entity_type,target_entity_id,metadata,uploaded_by
  ) values (
    v_module,v_path,v_file,nullif(p_payload->>'mime_type',''),
    nullif(p_payload->>'size_bytes','')::bigint,
    coalesce(nullif(trim(p_payload->>'title'),''),v_file),
    case when v_module='evidence' then 'remediation_action' else null end,
    v_target,coalesce(p_payload->'metadata','{}'::jsonb),v_user
  ) returning * into v_job;

  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_user,'user','secure_upload_registered','secure_upload_job',v_job.id::text,
    'compliance_'||v_module,to_jsonb(v_job),jsonb_build_object('storage_path',v_path));

  return jsonb_build_object(
    'ok',true,'job_id',v_job.id,'status',v_job.status,'module_key',v_job.module_key,
    'storage_path',v_job.storage_path,'uploaded_by',v_job.uploaded_by
  );
end $$;

create or replace function public.get_secure_upload_context_v1()
returns jsonb language sql security definer
set search_path=public
as $$
  select jsonb_build_object(
    'regulatory_documents',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',x.id,'code',x.document_code,'title',x.title,'status',x.status
      ) order by x.created_at desc)
      from (
        select id,document_code,title,status,created_at
        from public.regulatory_documents
        where document_code is not null
        order by created_at desc limit 20
      ) x
    ),'[]'::jsonb),
    'remediation_actions',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',x.id,'title',x.action_title,'status',x.status,
        'due_date',coalesce(x.revised_due_date,x.due_date),'priority',x.priority
      ) order by coalesce(x.revised_due_date,x.due_date))
      from (
        select id,action_title,status,due_date,revised_due_date,priority
        from public.remediation_actions
        where status<>'closed'
        order by coalesce(revised_due_date,due_date) limit 50
      ) x
    ),'[]'::jsonb)
  );
$$;

create or replace function public.claim_secure_upload_job_v1(p_job_id uuid,p_user_id uuid)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare v_job public.secure_upload_jobs%rowtype;
begin
  select * into v_job from public.secure_upload_jobs where id=p_job_id for update;
  if not found then raise exception 'Upload job not found'; end if;
  if v_job.uploaded_by<>p_user_id then raise exception 'Upload job owner mismatch'; end if;
  if v_job.status not in ('uploaded','processing') then raise exception 'Upload job cannot be claimed from status %',v_job.status; end if;
  update public.secure_upload_jobs set status='processing',claimed_at=coalesce(claimed_at,now()),updated_at=now()
    where id=p_job_id returning * into v_job;
  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state,metadata)
  values(p_user_id,'workflow','secure_upload_claimed','secure_upload_job',v_job.id::text,
    'compliance_'||v_job.module_key,to_jsonb(v_job),jsonb_build_object('source','secure-upload-intake-v1'));
  return to_jsonb(v_job);
end $$;

create or replace function public.complete_secure_upload_job_v1(
  p_job_id uuid,p_status text,p_result jsonb default '{}'::jsonb,p_error text default null
)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare v_job public.secure_upload_jobs%rowtype; v_status text:=lower(p_status);
begin
  if v_status not in ('completed','failed') then raise exception 'Completion status must be completed or failed'; end if;
  update public.secure_upload_jobs
    set status=v_status,workflow_result=coalesce(p_result,'{}'::jsonb),error_message=p_error,
        completed_at=now(),updated_at=now()
    where id=p_job_id returning * into v_job;
  if not found then raise exception 'Upload job not found'; end if;
  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_job.uploaded_by,'workflow','secure_upload_'||v_status,'secure_upload_job',v_job.id::text,
    'compliance_'||v_job.module_key,to_jsonb(v_job),jsonb_build_object('source','secure-upload-intake-v1'));
  return jsonb_build_object('ok',v_status='completed','job_id',v_job.id,'status',v_job.status,
    'module_key',v_job.module_key,'result',v_job.workflow_result,'error',v_job.error_message);
end $$;

revoke all on public.secure_upload_jobs from anon,authenticated;
grant select on public.secure_upload_jobs to authenticated;
grant all on public.secure_upload_jobs to service_role;

revoke all on function public.register_secure_upload_v1(jsonb) from public;
grant execute on function public.register_secure_upload_v1(jsonb) to authenticated;
revoke all on function public.get_secure_upload_context_v1() from public;
grant execute on function public.get_secure_upload_context_v1() to authenticated;
revoke all on function public.claim_secure_upload_job_v1(uuid,uuid) from public;
grant execute on function public.claim_secure_upload_job_v1(uuid,uuid) to service_role;
revoke all on function public.complete_secure_upload_job_v1(uuid,text,jsonb,text) from public;
grant execute on function public.complete_secure_upload_job_v1(uuid,text,jsonb,text) to service_role;

comment on table public.secure_upload_jobs is 'Authenticated private-file intake queue joining Noventra UI uploads to protected Phase 3–5 workflows.';

notify pgrst,'reload schema';
commit;
