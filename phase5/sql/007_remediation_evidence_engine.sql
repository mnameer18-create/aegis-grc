-- Noventra Phase 5 — Action, Remediation & Evidence Management
-- Additive and idempotent. Run after Phase 4 migration 006.

begin;

alter table public.remediation_actions
  add column if not exists severity text not null default 'medium',
  add column if not exists submitted_by uuid,
  add column if not exists metadata jsonb not null default '{}'::jsonb;

alter table public.evidence_items
  add column if not exists submitted_at timestamptz not null default now(),
  add column if not exists metadata jsonb not null default '{}'::jsonb;

do $$
begin
  if not exists (select 1 from pg_constraint where conname='remediation_actions_severity_check') then
    alter table public.remediation_actions add constraint remediation_actions_severity_check
      check (severity in ('low','medium','high','critical'));
  end if;
  if not exists (select 1 from pg_constraint where conname='evidence_items_review_status_check') then
    alter table public.evidence_items add constraint evidence_items_review_status_check
      check (review_status in ('pending_review','approved','rejected'));
  end if;
end $$;

create table if not exists public.remediation_date_extensions (
  id uuid primary key default gen_random_uuid(),
  action_id uuid not null references public.remediation_actions(id) on delete cascade,
  current_due_date date not null,
  requested_due_date date not null,
  reason text not null,
  status text not null default 'pending',
  requested_by uuid,
  requested_at timestamptz not null default now(),
  reviewed_by uuid,
  reviewed_at timestamptz,
  reviewer_comment text,
  metadata jsonb not null default '{}'::jsonb,
  check (requested_due_date > current_due_date),
  check (status in ('pending','approved','rejected'))
);

create index if not exists remediation_date_extensions_queue_idx
  on public.remediation_date_extensions(status, requested_at);

create or replace function public.create_remediation_action_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_finding public.gap_assessment_findings%rowtype;
  v_action public.remediation_actions%rowtype;
  v_due date;
  v_severity text;
  v_bu_id uuid;
begin
  select * into v_finding from public.gap_assessment_findings
   where id=(p_payload->>'finding_id')::uuid;
  if not found then raise exception 'Finding not found'; end if;
  if v_finding.outcome not in ('partially_compliant','non_compliant') then
    raise exception 'Only partially compliant or non-compliant findings can become actions';
  end if;
  if coalesce(v_finding.status,'') not in ('confirmed','reviewed','approved') then
    raise exception 'Finding requires human confirmation before remediation';
  end if;

  v_due := (p_payload->>'due_date')::date;
  if v_due < current_date then raise exception 'Due date cannot be in the past'; end if;
  v_severity := lower(coalesce(nullif(p_payload->>'severity',''),'medium'));
  if v_severity not in ('low','medium','high','critical') then raise exception 'Invalid severity'; end if;
  if nullif(p_payload->>'owner_business_unit_id','') is not null then
    v_bu_id := (p_payload->>'owner_business_unit_id')::uuid;
    if not exists(select 1 from public.business_units where id=v_bu_id and is_active) then
      raise exception 'Business Unit not found or inactive';
    end if;
  end if;

  insert into public.remediation_actions(
    finding_id,action_title,action_description,owner_id,owner_business_unit,
    owner_business_unit_id,priority,severity,status,due_date,created_by,metadata
  ) values (
    v_finding.id,coalesce(nullif(p_payload->>'action_title',''),v_finding.finding_summary,'Remediate compliance gap'),
    coalesce(p_payload->>'action_description',v_finding.gap_description),
    nullif(p_payload->>'owner_id','')::uuid,nullif(p_payload->>'owner_business_unit',''),
    v_bu_id,v_severity,v_severity,'open',v_due,nullif(p_payload->>'created_by','')::uuid,
    coalesce(p_payload->'metadata','{}'::jsonb)
  ) returning * into v_action;

  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,request_id,after_state,metadata)
  values(nullif(p_payload->>'created_by','')::uuid,'user','remediation_action_created','remediation_action',v_action.id::text,'compliance',p_payload->>'request_id',to_jsonb(v_action),jsonb_build_object('finding_id',v_finding.id));
  return jsonb_build_object('ok',true,'action_id',v_action.id,'status',v_action.status,'severity',v_action.severity,'due_date',v_action.due_date,'review_gate','evidence_required');
end $$;

create or replace function public.submit_remediation_evidence_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_action public.remediation_actions%rowtype; v_item public.evidence_items%rowtype;
begin
  select * into v_action from public.remediation_actions where id=(p_payload->>'action_id')::uuid;
  if not found then raise exception 'Remediation action not found'; end if;
  if v_action.status='closed' then raise exception 'Closed action cannot accept evidence'; end if;
  if coalesce(nullif(p_payload->>'file_name',''),nullif(p_payload->>'source_url',''),nullif(p_payload->>'description','')) is null then
    raise exception 'Evidence requires a file, source URL, or description';
  end if;
  insert into public.evidence_items(action_id,finding_id,evidence_type,title,description,file_name,storage_path,source_url,checksum_sha256,evidence_date,uploaded_by,review_status,metadata)
  values(v_action.id,v_action.finding_id,coalesce(nullif(p_payload->>'evidence_type',''),'document'),
    coalesce(nullif(p_payload->>'title',''),'Remediation evidence'),p_payload->>'description',p_payload->>'file_name',
    p_payload->>'storage_path',p_payload->>'source_url',p_payload->>'checksum_sha256',
    coalesce(nullif(p_payload->>'evidence_date','')::date,current_date),nullif(p_payload->>'uploaded_by','')::uuid,
    'pending_review',coalesce(p_payload->'metadata','{}'::jsonb)) returning * into v_item;
  update public.remediation_actions set status='pending_validation',completion_percent=100,
    submitted_for_validation_at=now(),submitted_by=nullif(p_payload->>'uploaded_by','')::uuid,updated_at=now()
    where id=v_action.id;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,request_id,after_state,metadata)
  values(nullif(p_payload->>'uploaded_by','')::uuid,'remediation_evidence_submitted','evidence_item',v_item.id::text,'compliance',p_payload->>'request_id',to_jsonb(v_item),jsonb_build_object('action_id',v_action.id));
  return jsonb_build_object('ok',true,'evidence_id',v_item.id,'action_id',v_action.id,'review_status',v_item.review_status,'action_status','pending_validation');
end $$;

create or replace function public.review_remediation_evidence_v1(p_evidence_id uuid,p_decision text,p_comment text default null,p_reviewer_id uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_item public.evidence_items%rowtype; v_decision text:=lower(p_decision);
begin
  if v_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  select * into v_item from public.evidence_items where id=p_evidence_id for update;
  if not found then raise exception 'Evidence not found'; end if;
  if v_item.review_status<>'pending_review' then raise exception 'Evidence has already been reviewed'; end if;
  update public.evidence_items set review_status=v_decision,reviewed_by=p_reviewer_id,reviewed_at=now(),reviewer_comment=p_comment where id=p_evidence_id returning * into v_item;
  update public.remediation_actions set status=case when v_decision='approved' then 'validated' else 'returned' end,
    validated_at=case when v_decision='approved' then now() else null end,validated_by=case when v_decision='approved' then p_reviewer_id else null end,updated_at=now()
    where id=v_item.action_id;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(p_reviewer_id,'remediation_evidence_'||v_decision,'evidence_item',v_item.id::text,'compliance',to_jsonb(v_item),jsonb_build_object('action_id',v_item.action_id,'comment',p_comment));
  return jsonb_build_object('ok',true,'evidence_id',v_item.id,'decision',v_decision,'action_id',v_item.action_id,'action_status',case when v_decision='approved' then 'validated' else 'returned' end);
end $$;

create or replace function public.request_remediation_extension_v1(p_action_id uuid,p_requested_due_date date,p_reason text,p_requested_by uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_action public.remediation_actions%rowtype; v_ext public.remediation_date_extensions%rowtype; v_current date;
begin
  select * into v_action from public.remediation_actions where id=p_action_id for update;
  if not found then raise exception 'Remediation action not found'; end if;
  if v_action.status='closed' then raise exception 'Closed action cannot be extended'; end if;
  if exists(select 1 from public.remediation_date_extensions where action_id=p_action_id and status='pending') then raise exception 'A date extension is already pending'; end if;
  v_current:=coalesce(v_action.revised_due_date,v_action.due_date);
  if p_requested_due_date<=v_current then raise exception 'Requested date must be later than the current due date'; end if;
  if nullif(trim(p_reason),'') is null then raise exception 'Extension reason is required'; end if;
  insert into public.remediation_date_extensions(action_id,current_due_date,requested_due_date,reason,requested_by)
  values(p_action_id,v_current,p_requested_due_date,p_reason,p_requested_by) returning * into v_ext;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state)
  values(p_requested_by,'remediation_extension_requested','remediation_date_extension',v_ext.id::text,'compliance',to_jsonb(v_ext));
  return jsonb_build_object('ok',true,'extension_id',v_ext.id,'action_id',p_action_id,'status','pending','requested_due_date',p_requested_due_date);
end $$;

create or replace function public.review_remediation_extension_v1(p_extension_id uuid,p_decision text,p_comment text default null,p_reviewer_id uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_ext public.remediation_date_extensions%rowtype; v_decision text:=lower(p_decision);
begin
  if v_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  select * into v_ext from public.remediation_date_extensions where id=p_extension_id for update;
  if not found then raise exception 'Extension request not found'; end if;
  if v_ext.status<>'pending' then raise exception 'Extension request has already been reviewed'; end if;
  update public.remediation_date_extensions set status=v_decision,reviewed_by=p_reviewer_id,reviewed_at=now(),reviewer_comment=p_comment where id=p_extension_id returning * into v_ext;
  if v_decision='approved' then update public.remediation_actions set revised_due_date=v_ext.requested_due_date,updated_at=now() where id=v_ext.action_id; end if;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(p_reviewer_id,'remediation_extension_'||v_decision,'remediation_date_extension',v_ext.id::text,'compliance',to_jsonb(v_ext),jsonb_build_object('comment',p_comment));
  return jsonb_build_object('ok',true,'extension_id',v_ext.id,'action_id',v_ext.action_id,'decision',v_decision,'effective_due_date',case when v_decision='approved' then v_ext.requested_due_date else v_ext.current_due_date end);
end $$;

create or replace function public.verify_remediation_closure_v1(p_action_id uuid,p_comment text,p_reviewer_id uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_action public.remediation_actions%rowtype; v_approved int; v_pending int;
begin
  select * into v_action from public.remediation_actions where id=p_action_id for update;
  if not found then raise exception 'Remediation action not found'; end if;
  if v_action.status='closed' then raise exception 'Action is already closed'; end if;
  select count(*) filter(where review_status='approved'),count(*) filter(where review_status='pending_review')
    into v_approved,v_pending from public.evidence_items where action_id=p_action_id;
  if v_approved=0 then raise exception 'At least one approved evidence item is required'; end if;
  if v_pending>0 then raise exception 'Pending evidence must be reviewed before closure'; end if;
  if nullif(trim(p_comment),'') is null then raise exception 'Closure verification comment is required'; end if;
  update public.remediation_actions set status='closed',completion_percent=100,validated_at=coalesce(validated_at,now()),validated_by=coalesce(validated_by,p_reviewer_id),closure_comment=p_comment,closed_at=now(),updated_at=now() where id=p_action_id returning * into v_action;
  update public.gap_assessment_findings set status='remediated',updated_at=now() where id=v_action.finding_id;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(p_reviewer_id,'remediation_closure_verified','remediation_action',v_action.id::text,'compliance',to_jsonb(v_action),jsonb_build_object('approved_evidence_count',v_approved,'comment',p_comment));
  return jsonb_build_object('ok',true,'action_id',v_action.id,'finding_id',v_action.finding_id,'status','closed','closed_at',v_action.closed_at,'approved_evidence_count',v_approved);
end $$;

create or replace view public.remediation_action_summary_v1 as
select a.id action_id,a.finding_id,a.action_title,a.action_description,a.owner_id,
  coalesce(b.name,a.owner_business_unit) business_unit,a.owner_business_unit_id,a.severity,a.status,
  a.due_date,a.revised_due_date,coalesce(a.revised_due_date,a.due_date) effective_due_date,
  a.completion_percent,a.submitted_for_validation_at,a.validated_at,a.closed_at,
  count(distinct e.id) evidence_count,count(distinct e.id) filter(where e.review_status='approved') approved_evidence_count,
  count(distinct e.id) filter(where e.review_status='pending_review') pending_evidence_count,
  count(distinct x.id) filter(where x.status='pending') pending_extension_count,a.updated_at
from public.remediation_actions a
left join public.business_units b on b.id=a.owner_business_unit_id
left join public.evidence_items e on e.action_id=a.id
left join public.remediation_date_extensions x on x.action_id=a.id
group by a.id,b.name;

create or replace function public.list_remediation_action_history_v1(p_action_id uuid)
returns table(occurred_at timestamptz,action text,actor_user_id uuid,entity_type text,entity_id text,metadata jsonb)
language sql security definer set search_path=public as $$
  select ae.occurred_at,ae.action,ae.actor_user_id,ae.entity_type,ae.entity_id,ae.metadata
  from public.audit_events ae
  where (ae.entity_type='remediation_action' and ae.entity_id=p_action_id::text)
     or (ae.metadata->>'action_id'=p_action_id::text)
     or (ae.entity_type='evidence_item' and exists(select 1 from public.evidence_items e where e.id::text=ae.entity_id and e.action_id=p_action_id))
     or (ae.entity_type='remediation_date_extension' and exists(select 1 from public.remediation_date_extensions x where x.id::text=ae.entity_id and x.action_id=p_action_id))
  order by ae.occurred_at;
$$;

alter table public.remediation_date_extensions enable row level security;
revoke all on public.remediation_date_extensions from anon,authenticated;
revoke all on public.remediation_action_summary_v1 from anon,authenticated;
grant select,insert,update,delete on public.remediation_date_extensions to service_role;
grant select on public.remediation_action_summary_v1 to service_role;
grant execute on function public.create_remediation_action_v1(jsonb) to service_role;
grant execute on function public.submit_remediation_evidence_v1(jsonb) to service_role;
grant execute on function public.review_remediation_evidence_v1(uuid,text,text,uuid) to service_role;
grant execute on function public.request_remediation_extension_v1(uuid,date,text,uuid) to service_role;
grant execute on function public.review_remediation_extension_v1(uuid,text,text,uuid) to service_role;
grant execute on function public.verify_remediation_closure_v1(uuid,text,uuid) to service_role;
grant execute on function public.list_remediation_action_history_v1(uuid) to service_role;

comment on table public.remediation_date_extensions is 'Controlled Noventra due-date extension requests and approval decisions.';
comment on view public.remediation_action_summary_v1 is 'Phase 5 remediation work queue with evidence, extension and closure readiness indicators.';

notify pgrst,'reload schema';
commit;
