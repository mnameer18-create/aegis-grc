-- Noventra Phase 7 — Regulatory CET / Control Effectiveness Testing
-- Additive and idempotent. Run after Phase 6 migration 008.

begin;

create table if not exists public.compliance_controls (
  id uuid primary key default gen_random_uuid(),
  control_code text not null unique,
  control_title text not null,
  control_description text,
  control_type text not null default 'preventive',
  control_frequency text not null default 'continuous',
  owner_business_unit_id uuid references public.business_units(id),
  owner_business_unit text,
  owner_id uuid,
  internal_document_section_id uuid references public.internal_document_sections(id),
  status text not null default 'active',
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (control_type in ('preventive','detective','corrective','directive')),
  check (control_frequency in ('continuous','daily','weekly','monthly','quarterly','semi_annual','annual','event_driven')),
  check (status in ('draft','active','inactive','retired'))
);

create table if not exists public.regulatory_control_mappings (
  id uuid primary key default gen_random_uuid(),
  regulatory_clause_id uuid not null references public.regulatory_clauses(id) on delete cascade,
  control_id uuid not null references public.compliance_controls(id) on delete cascade,
  coverage_type text not null default 'primary',
  mapping_rationale text,
  mapping_status text not null default 'confirmed',
  mapped_by uuid,
  mapped_at timestamptz not null default now(),
  reviewed_by uuid,
  reviewed_at timestamptz,
  metadata jsonb not null default '{}'::jsonb,
  unique(regulatory_clause_id,control_id),
  check (coverage_type in ('primary','supporting','compensating')),
  check (mapping_status in ('proposed','confirmed','rejected'))
);

create table if not exists public.cet_evidence_items (
  id uuid primary key default gen_random_uuid(),
  cet_item_id uuid not null references public.cet_items(id) on delete cascade,
  evidence_type text not null default 'document',
  title text not null,
  description text,
  file_name text,
  storage_path text,
  source_url text,
  checksum_sha256 text,
  evidence_date date,
  submitted_by uuid,
  submitted_at timestamptz not null default now(),
  review_status text not null default 'pending_review',
  reviewed_by uuid,
  reviewed_at timestamptz,
  reviewer_comment text,
  metadata jsonb not null default '{}'::jsonb,
  check (review_status in ('pending_review','approved','rejected'))
);

alter table public.cet_assessments
  add column if not exists regulatory_document_id uuid references public.regulatory_documents(id),
  add column if not exists test_frequency text,
  add column if not exists methodology text,
  add column if not exists submitted_at timestamptz,
  add column if not exists metadata jsonb not null default '{}'::jsonb;

alter table public.cet_items
  add column if not exists regulatory_clause_id uuid references public.regulatory_clauses(id),
  add column if not exists control_id uuid references public.compliance_controls(id),
  add column if not exists test_frequency text,
  add column if not exists methodology text,
  add column if not exists sample_size integer,
  add column if not exists expected_result text,
  add column if not exists actual_result text,
  add column if not exists effectiveness_rating text not null default 'not_tested',
  add column if not exists tested_by uuid,
  add column if not exists tested_at timestamptz,
  add column if not exists review_status text not null default 'pending_review',
  add column if not exists reviewed_by uuid,
  add column if not exists reviewed_at timestamptz,
  add column if not exists metadata jsonb not null default '{}'::jsonb;

alter table public.remediation_actions drop constraint if exists remediation_actions_finding_id_fkey;
alter table public.remediation_actions alter column finding_id drop not null;
alter table public.remediation_actions
  add constraint remediation_actions_finding_id_fkey foreign key(finding_id) references public.gap_assessment_findings(id) on delete cascade;
alter table public.remediation_actions
  add column if not exists cet_item_id uuid references public.cet_items(id) on delete cascade;

do $$ begin
  if not exists(select 1 from pg_constraint where conname='cet_items_effectiveness_rating_check') then
    alter table public.cet_items add constraint cet_items_effectiveness_rating_check
      check(effectiveness_rating in ('effective','partially_effective','ineffective','not_tested','not_applicable'));
  end if;
  if not exists(select 1 from pg_constraint where conname='cet_items_review_status_check') then
    alter table public.cet_items add constraint cet_items_review_status_check
      check(review_status in ('pending_review','confirmed','returned'));
  end if;
  if not exists(select 1 from pg_constraint where conname='remediation_actions_source_check') then
    alter table public.remediation_actions add constraint remediation_actions_source_check
      check(finding_id is not null or cet_item_id is not null);
  end if;
end $$;

create index if not exists regulatory_control_mappings_clause_idx on public.regulatory_control_mappings(regulatory_clause_id,mapping_status);
create index if not exists cet_items_control_idx on public.cet_items(control_id,effectiveness_rating,review_status);
create index if not exists cet_evidence_review_idx on public.cet_evidence_items(review_status,submitted_at);
create unique index if not exists remediation_actions_cet_item_uq on public.remediation_actions(cet_item_id) where cet_item_id is not null;

create or replace function public.map_regulatory_control_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_map public.regulatory_control_mappings%rowtype;
begin
  insert into public.regulatory_control_mappings(regulatory_clause_id,control_id,coverage_type,mapping_rationale,mapping_status,mapped_by,reviewed_by,reviewed_at,metadata)
  values((p_payload->>'regulatory_clause_id')::uuid,(p_payload->>'control_id')::uuid,
    coalesce(nullif(p_payload->>'coverage_type',''),'primary'),p_payload->>'mapping_rationale',
    coalesce(nullif(p_payload->>'mapping_status',''),'confirmed'),nullif(p_payload->>'mapped_by','')::uuid,
    nullif(p_payload->>'reviewed_by','')::uuid,case when coalesce(p_payload->>'mapping_status','confirmed')='confirmed' then now() end,
    coalesce(p_payload->'metadata','{}'::jsonb))
  on conflict(regulatory_clause_id,control_id) do update set coverage_type=excluded.coverage_type,
    mapping_rationale=excluded.mapping_rationale,mapping_status=excluded.mapping_status,
    reviewed_by=excluded.reviewed_by,reviewed_at=excluded.reviewed_at,metadata=excluded.metadata
  returning * into v_map;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state)
  values(nullif(p_payload->>'mapped_by','')::uuid,'regulatory_control_mapped','regulatory_control_mapping',v_map.id::text,'compliance_cet',to_jsonb(v_map));
  return jsonb_build_object('ok',true,'mapping_id',v_map.id,'status',v_map.mapping_status);
end $$;

create or replace function public.create_cet_assessment_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_assessment public.cet_assessments%rowtype; v_item jsonb; v_count integer:=0;
begin
  insert into public.cet_assessments(title,assessment_type,business_unit,business_unit_id,owner_id,reviewer_id,
    period_start,period_end,status,due_date,regulatory_document_id,test_frequency,methodology,metadata,created_by)
  values(coalesce(nullif(p_payload->>'title',''),'Regulatory Control Effectiveness Test'),'regulatory_cet',
    p_payload->>'business_unit',nullif(p_payload->>'business_unit_id','')::uuid,nullif(p_payload->>'tester_id','')::uuid,
    nullif(p_payload->>'reviewer_id','')::uuid,nullif(p_payload->>'period_start','')::date,
    nullif(p_payload->>'period_end','')::date,'in_progress',nullif(p_payload->>'due_date','')::date,
    nullif(p_payload->>'regulatory_document_id','')::uuid,p_payload->>'test_frequency',p_payload->>'methodology',
    coalesce(p_payload->'metadata','{}'::jsonb),nullif(p_payload->>'created_by','')::uuid) returning * into v_assessment;
  for v_item in select value from jsonb_array_elements(coalesce(p_payload->'items','[]'::jsonb)) loop
    v_count:=v_count+1;
    insert into public.cet_items(cet_assessment_id,item_order,question,response_type,regulatory_clause_id,control_id,
      test_frequency,methodology,sample_size,expected_result,evidence_required,metadata)
    values(v_assessment.id,v_count,coalesce(nullif(v_item->>'question',''),'Test control design and operating effectiveness'),
      'effectiveness_rating',(v_item->>'regulatory_clause_id')::uuid,(v_item->>'control_id')::uuid,
      v_item->>'test_frequency',v_item->>'methodology',nullif(v_item->>'sample_size','')::integer,
      v_item->>'expected_result',coalesce((v_item->>'evidence_required')::boolean,true),coalesce(v_item->'metadata','{}'::jsonb));
  end loop;
  if v_count=0 then raise exception 'At least one CET item is required'; end if;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(nullif(p_payload->>'created_by','')::uuid,'cet_assessment_created','cet_assessment',v_assessment.id::text,'compliance_cet',to_jsonb(v_assessment),jsonb_build_object('item_count',v_count));
  return jsonb_build_object('ok',true,'assessment_id',v_assessment.id,'status',v_assessment.status,'items_created',v_count);
end $$;

create or replace function public.record_cet_test_result_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_item public.cet_items%rowtype; v_rating text:=lower(p_payload->>'effectiveness_rating'); v_evidence public.cet_evidence_items%rowtype;
begin
  if v_rating not in ('effective','partially_effective','ineffective','not_tested','not_applicable') then raise exception 'Invalid effectiveness rating'; end if;
  update public.cet_items set effectiveness_rating=v_rating,response_value=v_rating,
    actual_result=p_payload->>'actual_result',assessor_comment=p_payload->>'assessor_comment',
    tested_by=nullif(p_payload->>'tested_by','')::uuid,tested_at=now(),review_status='pending_review',updated_at=now()
    where id=(p_payload->>'cet_item_id')::uuid returning * into v_item;
  if not found then raise exception 'CET item not found'; end if;
  if p_payload ? 'evidence' then
    insert into public.cet_evidence_items(cet_item_id,evidence_type,title,description,file_name,storage_path,source_url,evidence_date,submitted_by,review_status,metadata)
    values(v_item.id,coalesce(nullif(p_payload->'evidence'->>'evidence_type',''),'document'),
      coalesce(nullif(p_payload->'evidence'->>'title',''),'CET evidence'),p_payload->'evidence'->>'description',
      p_payload->'evidence'->>'file_name',p_payload->'evidence'->>'storage_path',p_payload->'evidence'->>'source_url',
      coalesce(nullif(p_payload->'evidence'->>'evidence_date','')::date,current_date),nullif(p_payload->>'tested_by','')::uuid,
      'pending_review',coalesce(p_payload->'evidence'->'metadata','{}'::jsonb)) returning * into v_evidence;
  end if;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(nullif(p_payload->>'tested_by','')::uuid,'cet_test_result_recorded','cet_item',v_item.id::text,'compliance_cet',to_jsonb(v_item),jsonb_build_object('evidence_id',v_evidence.id));
  return jsonb_build_object('ok',true,'cet_item_id',v_item.id,'rating',v_rating,'review_status','pending_review','evidence_id',v_evidence.id);
end $$;

create or replace function public.review_cet_item_v1(p_cet_item_id uuid,p_decision text,p_comment text default null,p_reviewer_id uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_item public.cet_items%rowtype; v_decision text:=lower(p_decision);
begin
  if v_decision not in ('confirmed','returned') then raise exception 'Decision must be confirmed or returned'; end if;
  update public.cet_items set review_status=v_decision,reviewer_comment=p_comment,reviewed_by=p_reviewer_id,reviewed_at=now(),updated_at=now()
    where id=p_cet_item_id and effectiveness_rating<>'not_tested' returning * into v_item;
  if not found then raise exception 'Tested CET item not found'; end if;
  update public.cet_evidence_items set review_status=case when v_decision='confirmed' then 'approved' else 'rejected' end,
    reviewed_by=p_reviewer_id,reviewed_at=now(),reviewer_comment=p_comment where cet_item_id=p_cet_item_id and review_status='pending_review';
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state)
  values(p_reviewer_id,'cet_item_'||v_decision,'cet_item',v_item.id::text,'compliance_cet',to_jsonb(v_item));
  return jsonb_build_object('ok',true,'cet_item_id',v_item.id,'rating',v_item.effectiveness_rating,'review_status',v_decision);
end $$;

create or replace function public.complete_cet_assessment_v1(p_assessment_id uuid,p_approver_id uuid default null,p_comment text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_total integer; v_ready integer; v_score numeric(7,2); v_rating text; v_actions integer:=0; r record;
begin
  select count(*),count(*) filter(where review_status='confirmed') into v_total,v_ready from public.cet_items where cet_assessment_id=p_assessment_id;
  if v_total=0 then raise exception 'CET assessment has no items'; end if;
  if v_ready<>v_total then raise exception 'All CET items require reviewer confirmation'; end if;
  select round(avg(case effectiveness_rating when 'effective' then 100 when 'partially_effective' then 50 when 'ineffective' then 0 end),2)
    into v_score from public.cet_items where cet_assessment_id=p_assessment_id and effectiveness_rating<>'not_applicable';
  select case when count(*) filter(where effectiveness_rating='ineffective')>0 then 'ineffective'
    when count(*) filter(where effectiveness_rating='partially_effective')>0 then 'partially_effective'
    when count(*) filter(where effectiveness_rating='effective')>0 then 'effective' else 'not_applicable' end
    into v_rating from public.cet_items where cet_assessment_id=p_assessment_id;
  for r in select i.*,a.business_unit,a.business_unit_id from public.cet_items i join public.cet_assessments a on a.id=i.cet_assessment_id
    where i.cet_assessment_id=p_assessment_id and i.effectiveness_rating='ineffective'
  loop
    insert into public.remediation_actions(cet_item_id,action_title,action_description,owner_business_unit,owner_business_unit_id,priority,severity,status,due_date,metadata)
    values(r.id,'Remediate ineffective control: '||coalesce((select control_title from public.compliance_controls where id=r.control_id),r.question),
      coalesce(r.actual_result,'Control effectiveness test identified an ineffective control.'),r.business_unit,r.business_unit_id,'high','high','open',current_date+30,
      jsonb_build_object('source','regulatory_cet','assessment_id',p_assessment_id))
    on conflict(cet_item_id) where cet_item_id is not null do nothing;
    if found then v_actions:=v_actions+1; end if;
  end loop;
  update public.cet_assessments set status='approved',score=v_score,rating=v_rating,summary=coalesce(p_comment,'CET completed with independent review.'),approved_at=now(),approved_by=p_approver_id,updated_at=now() where id=p_assessment_id;
  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(p_approver_id,'cet_assessment_completed','cet_assessment',p_assessment_id::text,'compliance_cet',jsonb_build_object('rating',v_rating,'score',v_score),jsonb_build_object('remediation_actions_created',v_actions));
  return jsonb_build_object('ok',true,'assessment_id',p_assessment_id,'status','approved','rating',v_rating,'score',v_score,'remediation_actions_created',v_actions);
end $$;

create or replace function public.run_phase7_controlled_test_v1(p_as_of date default current_date)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_doc uuid; v_assessment uuid; v_clauses uuid[]; v_controls uuid[]; v_control uuid; v_item_ids uuid[]; v_result jsonb; i integer; v_ratings text[]:=array['effective','partially_effective','ineffective','not_applicable'];
begin
  select id into v_doc from public.regulatory_documents where document_code='BNM-GUIDANCE-BO-2020' limit 1;
  if v_doc is null then select id into v_doc from public.regulatory_documents order by created_at limit 1; end if;
  select array_agg(id order by clause_number) into v_clauses from (select id,clause_number from public.regulatory_clauses where document_id=v_doc order by clause_number limit 4) q;
  if coalesce(array_length(v_clauses,1),0)<4 then raise exception 'Four regulatory clauses are required for controlled CET'; end if;
  for i in 1..4 loop
    insert into public.compliance_controls(control_code,control_title,control_description,control_type,control_frequency,owner_business_unit,status,metadata)
    values('CET-BO-00'||i,(array['Beneficial owner identification','Independent identity verification','Complex structure escalation','Periodic ownership refresh'])[i],
      'Controlled Phase 7 control mapped to a BNM beneficial ownership requirement.',
      (array['preventive','detective','directive','detective'])[i],(array['continuous','event_driven','event_driven','annual'])[i],'Compliance','active',jsonb_build_object('test_type','phase7_controlled'))
    on conflict(control_code) do update set control_title=excluded.control_title,updated_at=now() returning id into v_control;
    v_controls[i]:=v_control;
    perform public.map_regulatory_control_v1(jsonb_build_object('regulatory_clause_id',v_clauses[i],'control_id',v_controls[i],
      'coverage_type','primary','mapping_rationale','Controlled Phase 7 regulatory-to-control mapping.','mapping_status','confirmed','metadata',jsonb_build_object('test_type','phase7_controlled')));
  end loop;
  select id into v_assessment from public.cet_assessments where metadata->>'test_type'='phase7_controlled' and metadata->>'as_of'=p_as_of::text order by created_at desc limit 1;
  if v_assessment is null then
    select (public.create_cet_assessment_v1(jsonb_build_object('title','BNM Beneficial Ownership CET — Controlled Test','business_unit','Compliance','period_start',p_as_of-30,'period_end',p_as_of,
      'due_date',p_as_of+14,'regulatory_document_id',v_doc,'test_frequency','annual','methodology','Inspection, reperformance and sample-based evidence review',
      'metadata',jsonb_build_object('test_type','phase7_controlled','as_of',p_as_of),
      'items',(select jsonb_agg(jsonb_build_object('regulatory_clause_id',v_clauses[x],'control_id',v_controls[x],'question','Test design and operating effectiveness','test_frequency','annual','methodology',(array['inspection','reperformance','inquiry_and_inspection','inspection'])[x],'sample_size',case when x=4 then 0 else 5 end,'expected_result','Control operates as designed','evidence_required',x<>4)) from generate_series(1,4) x)))->>'assessment_id')::uuid into v_assessment;
  end if;
  select array_agg(id order by item_order) into v_item_ids from public.cet_items where cet_assessment_id=v_assessment;
  for i in 1..4 loop
    perform public.record_cet_test_result_v1(jsonb_strip_nulls(jsonb_build_object('cet_item_id',v_item_ids[i],'effectiveness_rating',v_ratings[i],
      'actual_result',(array['Control operated consistently across the sample.','Control operated but one evidence record was incomplete.','Escalation approval was missing for two complex ownership cases.','Requirement was not applicable to the selected product population.'])[i],
      'assessor_comment','Controlled Phase 7 test result.',
      'evidence',case when i=4 then null else jsonb_build_object('title','Controlled CET evidence '||i,'description','Synthetic evidence for controlled lifecycle verification.','file_name','cet_control_'||i||'_evidence.pdf','storage_path','controlled-test/phase7/cet_control_'||i||'_evidence.pdf','evidence_date',p_as_of) end)));
    perform public.review_cet_item_v1(v_item_ids[i],'confirmed','Independent reviewer confirmed the result.');
  end loop;
  v_result:=public.complete_cet_assessment_v1(v_assessment,null,'Controlled CET completed and approved.');
  return v_result||jsonb_build_object('items_tested',4,'controls_mapped',4,'evidence_items',(select count(*) from public.cet_evidence_items where cet_item_id=any(v_item_ids)));
end $$;

create or replace view public.cet_dashboard_v1 as
select a.id assessment_id,a.title,a.business_unit,a.status,a.test_frequency,a.methodology,a.period_start,a.period_end,a.due_date,a.score,a.rating,
  count(i.id) item_count,count(i.id) filter(where i.review_status='confirmed') confirmed_count,
  count(i.id) filter(where i.effectiveness_rating='effective') effective_count,
  count(i.id) filter(where i.effectiveness_rating='partially_effective') partially_effective_count,
  count(i.id) filter(where i.effectiveness_rating='ineffective') ineffective_count,
  count(i.id) filter(where i.effectiveness_rating='not_applicable') not_applicable_count,
  count(ra.id) remediation_action_count,a.approved_at,a.updated_at
from public.cet_assessments a left join public.cet_items i on i.cet_assessment_id=a.id
left join public.remediation_actions ra on ra.cet_item_id=i.id group by a.id;

alter table public.compliance_controls enable row level security;
alter table public.regulatory_control_mappings enable row level security;
alter table public.cet_evidence_items enable row level security;
revoke all on public.compliance_controls,public.regulatory_control_mappings,public.cet_evidence_items from anon,authenticated;
revoke all on public.cet_dashboard_v1 from anon,authenticated;
grant select,insert,update,delete on public.compliance_controls,public.regulatory_control_mappings,public.cet_evidence_items to service_role;
grant select on public.cet_dashboard_v1 to service_role;
grant execute on function public.map_regulatory_control_v1(jsonb) to service_role;
grant execute on function public.create_cet_assessment_v1(jsonb) to service_role;
grant execute on function public.record_cet_test_result_v1(jsonb) to service_role;
grant execute on function public.review_cet_item_v1(uuid,text,text,uuid) to service_role;
grant execute on function public.complete_cet_assessment_v1(uuid,uuid,text) to service_role;
grant execute on function public.run_phase7_controlled_test_v1(date) to service_role;
comment on view public.cet_dashboard_v1 is 'Phase 7 regulatory CET summary with reviewed effectiveness ratings and auto-remediation coverage.';
notify pgrst,'reload schema';
commit;
