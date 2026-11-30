-- Noventra Phase 10 — Platform-wide grounded intelligence
-- Governed AI query history, exact citations, draft suggestions and human review.

begin;

create table if not exists public.ai_policy_settings (
  scope_key text primary key default 'default',
  mode text not null default 'assist',
  enabled_modules jsonb not null default '["all","regulatory","gap_assessment","remediation","evidence","cet","workflow","dashboard"]'::jsonb,
  external_model_enabled boolean not null default true,
  human_review_required boolean not null default true,
  autonomous_approval_allowed boolean not null default false,
  configuration jsonb not null default '{"max_sources":8,"minimum_similarity":0.55,"retain_prompt":false}'::jsonb,
  updated_by uuid,
  updated_at timestamptz not null default now(),
  check (mode in ('disabled','assist','advanced')),
  check (jsonb_typeof(enabled_modules)='array'),
  check (autonomous_approval_allowed=false)
);

insert into public.ai_policy_settings(scope_key)
values('default') on conflict(scope_key) do nothing;

create table if not exists public.intelligence_queries (
  id uuid primary key default gen_random_uuid(),
  requester_user_id uuid not null,
  question text not null,
  module_scope text not null default 'all',
  entity_type text,
  entity_id text,
  answer text not null,
  mode text not null default 'platform_grounded',
  model text,
  regulatory_sources_verified boolean not null default false,
  no_evidence boolean not null default false,
  human_review_required boolean not null default true,
  confidence numeric(5,4),
  status text not null default 'draft',
  reviewed_by uuid,
  reviewed_at timestamptz,
  reviewer_comment text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check (char_length(question) between 1 and 4000),
  check (module_scope in ('all','regulatory','gap_assessment','remediation','evidence','cet','workflow','dashboard')),
  check (status in ('draft','approved','rejected')),
  check (human_review_required=true)
);

create table if not exists public.intelligence_citations (
  id uuid primary key default gen_random_uuid(),
  intelligence_query_id uuid not null references public.intelligence_queries(id) on delete cascade,
  citation_id text not null,
  source_kind text not null default 'regulatory_chunk',
  regulatory_chunk_id bigint references public.regulatory_chunks(id),
  regulatory_document_id uuid references public.regulatory_documents(id),
  document_title text not null,
  source_org text,
  source_url text,
  version_label text,
  effective_date date,
  page_number integer,
  section_title text,
  content_excerpt text,
  similarity numeric(7,6),
  created_at timestamptz not null default now(),
  unique(intelligence_query_id,citation_id),
  check (citation_id ~ '^S[1-9][0-9]*$')
);

create table if not exists public.intelligence_suggestions (
  id uuid primary key default gen_random_uuid(),
  intelligence_query_id uuid not null references public.intelligence_queries(id) on delete cascade,
  module_key text not null,
  suggestion text not null,
  rationale text,
  risk_level text not null default 'medium',
  target_entity_type text,
  target_entity_id text,
  status text not null default 'draft',
  reviewed_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  check (risk_level in ('low','medium','high','critical')),
  check (status in ('draft','accepted','rejected'))
);

create index if not exists intelligence_queries_user_idx on public.intelligence_queries(requester_user_id,created_at desc);
create index if not exists intelligence_citations_query_idx on public.intelligence_citations(intelligence_query_id,citation_id);
create index if not exists intelligence_suggestions_query_idx on public.intelligence_suggestions(intelligence_query_id,status);

alter table public.ai_policy_settings enable row level security;
alter table public.intelligence_queries enable row level security;
alter table public.intelligence_citations enable row level security;
alter table public.intelligence_suggestions enable row level security;

revoke all on public.ai_policy_settings,public.intelligence_queries,public.intelligence_citations,public.intelligence_suggestions from anon,authenticated;
grant all on public.ai_policy_settings,public.intelligence_queries,public.intelligence_citations,public.intelligence_suggestions to service_role;

create or replace function public.get_phase10_intelligence_context_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_module text:=coalesce(nullif(trim(p_payload->>'module_scope'),''),'all');
  v_entity_type text:=nullif(trim(p_payload->>'entity_type'),'');
  v_entity_id text:=nullif(trim(p_payload->>'entity_id'),'');
begin
  if v_module not in ('all','regulatory','gap_assessment','remediation','evidence','cet','workflow','dashboard') then
    raise exception 'Unsupported intelligence module scope';
  end if;

  return jsonb_build_object(
    'policy',(select to_jsonb(p) from public.ai_policy_settings p where p.scope_key='default'),
    'module_scope',v_module,
    'entity_type',v_entity_type,
    'entity_id',v_entity_id,
    'regulatory',case when v_module in ('all','regulatory','gap_assessment','cet') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from (
        select c.id clause_id,d.title document_title,d.document_code,d.source_org,d.source_url,d.version_label,
          c.clause_number,c.clause_title,c.section_title,c.page_start,c.page_end,c.classification,
          c.requirement_text,c.guidance_text,c.applicability_status,c.review_status,c.updated_at
        from public.regulatory_clauses c join public.regulatory_documents d on d.id=c.document_id
        where v_entity_id is null or c.id::text=v_entity_id or d.id::text=v_entity_id
        order by c.updated_at desc limit 20
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'gap_assessments',case when v_module in ('all','gap_assessment') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from (
        select a.id assessment_id,a.title,a.business_unit,a.status,a.overall_outcome,a.summary,a.updated_at,
          count(f.id)::integer total_findings,
          count(f.id) filter(where f.outcome='partially_compliant')::integer partial_findings,
          count(f.id) filter(where f.outcome='non_compliant')::integer non_compliant_findings,
          count(f.id) filter(where f.status<>'confirmed')::integer pending_review
        from public.gap_assessments a left join public.gap_assessment_findings f on f.assessment_id=a.id
        where v_entity_id is null or a.id::text=v_entity_id or f.id::text=v_entity_id
        group by a.id order by a.updated_at desc limit 20
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'gap_findings',case when v_module in ('all','gap_assessment') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from (
        select f.id finding_id,f.assessment_id,c.clause_number,c.requirement_text,f.outcome,f.finding_summary,
          f.gap_description,f.existing_control,f.assessor_rationale,f.ai_confidence,f.status,f.reviewer_comment,f.updated_at
        from public.gap_assessment_findings f join public.regulatory_clauses c on c.id=f.regulatory_clause_id
        where v_entity_id is null or f.id::text=v_entity_id or f.assessment_id::text=v_entity_id
        order by f.updated_at desc limit 30
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'remediation',case when v_module in ('all','remediation','evidence') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from (
        select r.id action_id,r.action_title,r.action_description,r.owner_business_unit,r.severity,r.status,
          r.due_date,r.revised_due_date,coalesce(r.revised_due_date,r.due_date) effective_due_date,
          r.completion_percent,r.finding_id,r.cet_item_id,r.updated_at,
          count(e.id)::integer evidence_count,count(e.id) filter(where e.review_status='pending_review')::integer pending_evidence
        from public.remediation_actions r left join public.evidence_items e on e.action_id=r.id
        where v_entity_id is null or r.id::text=v_entity_id or e.id::text=v_entity_id
        group by r.id order by r.updated_at desc limit 30
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'evidence',case when v_module in ('all','remediation','evidence') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select e.id evidence_id,e.action_id,e.title,e.evidence_type,e.description,e.file_name,e.source_url,
          e.evidence_date,e.review_status,e.reviewer_comment,e.created_at
        from public.evidence_items e
        where v_entity_id is null or e.id::text=v_entity_id or e.action_id::text=v_entity_id
        order by e.created_at desc limit 30
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'cet',case when v_module in ('all','cet') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from (
        select a.id assessment_id,a.title,a.business_unit,a.status,a.score,a.rating,a.test_frequency,a.methodology,a.updated_at,
          count(i.id)::integer item_count,count(i.id) filter(where i.review_status='confirmed')::integer reviewed_count,
          count(i.id) filter(where i.effectiveness_rating='ineffective')::integer ineffective_count
        from public.cet_assessments a left join public.cet_items i on i.cet_assessment_id=a.id
        where v_entity_id is null or a.id::text=v_entity_id or i.id::text=v_entity_id
        group by a.id order by a.updated_at desc limit 20
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'workflows',case when v_module in ('all','workflow') then coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc) from (
        select id workflow_definition_id,name,module_key,version,status,is_active,routing_rules,updated_at
        from public.workflow_definitions
        where v_entity_id is null or id::text=v_entity_id
        order by updated_at desc limit 20
      ) x
    ),'[]'::jsonb) else '[]'::jsonb end,
    'dashboard',case when v_module in ('all','dashboard') then jsonb_build_object(
      'open_actions',(select count(*) from public.remediation_actions where status<>'closed'),
      'overdue_actions',(select count(*) from public.remediation_actions where status<>'closed' and coalesce(revised_due_date,due_date)<current_date),
      'pending_evidence',(select count(*) from public.evidence_items where review_status='pending_review'),
      'pending_gap_reviews',(select count(*) from public.gap_assessment_findings where status<>'confirmed'),
      'ineffective_controls',(select count(*) from public.cet_items where effectiveness_rating='ineffective')
    ) else '{}'::jsonb end,
    'guardrails',jsonb_build_object(
      'regulatory_claims_require_citations',true,
      'human_review_required',true,
      'autonomous_approval_allowed',false,
      'may_draft_actions',true,
      'may_change_controlled_records',false
    )
  );
end $$;

create or replace function public.record_phase10_intelligence_response_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_user uuid:=nullif(p_payload->>'requester_user_id','')::uuid;
  v_question text:=nullif(trim(p_payload->>'question'),'');
  v_answer text:=nullif(trim(p_payload->>'answer'),'');
  v_module text:=coalesce(nullif(trim(p_payload->>'module_scope'),''),'all');
  v_citations jsonb:=coalesce(p_payload->'citations','[]'::jsonb);
  v_suggestions jsonb:=coalesce(p_payload->'suggestions','[]'::jsonb);
  v_grounded boolean:=coalesce((p_payload->>'regulatory_sources_verified')::boolean,false);
  v_no_evidence boolean:=coalesce((p_payload->>'no_evidence')::boolean,false);
  v_query public.intelligence_queries%rowtype;
  c jsonb;
  s jsonb;
begin
  if v_user is null or v_question is null or v_answer is null then raise exception 'requester_user_id, question and answer are required'; end if;
  if v_module not in ('all','regulatory','gap_assessment','remediation','evidence','cet','workflow','dashboard') then raise exception 'Unsupported module scope'; end if;
  if jsonb_typeof(v_citations)<>'array' or jsonb_typeof(v_suggestions)<>'array' then raise exception 'citations and suggestions must be arrays'; end if;
  if v_grounded and jsonb_array_length(v_citations)=0 then raise exception 'A grounded regulatory response requires citations'; end if;
  if v_no_evidence and v_grounded then raise exception 'No-evidence and verified-source states cannot both be true'; end if;

  insert into public.intelligence_queries(requester_user_id,question,module_scope,entity_type,entity_id,answer,mode,model,
    regulatory_sources_verified,no_evidence,human_review_required,confidence,status,metadata)
  values(v_user,v_question,v_module,nullif(p_payload->>'entity_type',''),nullif(p_payload->>'entity_id',''),v_answer,
    'platform_grounded',nullif(p_payload->>'model',''),v_grounded,v_no_evidence,true,
    case when nullif(p_payload->>'confidence','') is null then null else greatest(0,least((p_payload->>'confidence')::numeric,1)) end,
    'draft',coalesce(p_payload->'metadata','{}'::jsonb)) returning * into v_query;

  for c in select value from jsonb_array_elements(v_citations) loop
    if coalesce(c->>'citation_id','') !~ '^S[1-9][0-9]*$' or nullif(trim(c->>'document_title'),'') is null then
      raise exception 'Every citation requires a valid citation_id and document_title';
    end if;
    insert into public.intelligence_citations(intelligence_query_id,citation_id,source_kind,regulatory_chunk_id,regulatory_document_id,
      document_title,source_org,source_url,version_label,effective_date,page_number,section_title,content_excerpt,similarity)
    values(v_query.id,c->>'citation_id',coalesce(nullif(c->>'source_kind',''),'regulatory_chunk'),nullif(c->>'chunk_id','')::bigint,
      nullif(c->>'document_id','')::uuid,c->>'document_title',c->>'source_org',c->>'source_url',c->>'version_label',
      nullif(c->>'effective_date','')::date,nullif(c->>'page_number','')::integer,c->>'section_title',left(coalesce(c->>'content_excerpt',''),1200),
      nullif(c->>'similarity','')::numeric);
  end loop;

  for s in select value from jsonb_array_elements(v_suggestions) loop
    if nullif(trim(s->>'suggestion'),'') is not null then
      insert into public.intelligence_suggestions(intelligence_query_id,module_key,suggestion,rationale,risk_level,target_entity_type,target_entity_id)
      values(v_query.id,coalesce(nullif(s->>'module_key',''),v_module),s->>'suggestion',s->>'rationale',
        case when coalesce(s->>'risk_level','medium') in ('low','medium','high','critical') then coalesce(s->>'risk_level','medium') else 'medium' end,
        nullif(s->>'target_entity_type',''),nullif(s->>'target_entity_id',''));
    end if;
  end loop;

  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_user,'intelligence_response_created','intelligence_query',v_query.id::text,'intelligence',
    jsonb_build_object('status','draft','regulatory_sources_verified',v_grounded,'no_evidence',v_no_evidence),
    jsonb_build_object('module_scope',v_module,'citation_count',jsonb_array_length(v_citations),'suggestion_count',jsonb_array_length(v_suggestions),'human_review_required',true));

  return jsonb_build_object('ok',true,'query_id',v_query.id,'status','draft','human_review_required',true,
    'citation_count',jsonb_array_length(v_citations),'suggestion_count',jsonb_array_length(v_suggestions));
end $$;

create or replace function public.review_phase10_intelligence_response_v1(p_query_id uuid,p_decision text,p_comment text default null)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare v_user uuid:=auth.uid(); v_decision text:=lower(trim(p_decision)); v_query public.intelligence_queries%rowtype;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  if v_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  select * into v_query from public.intelligence_queries where id=p_query_id for update;
  if not found then raise exception 'Intelligence response not found'; end if;
  if v_query.status<>'draft' then raise exception 'Intelligence response has already been reviewed'; end if;

  update public.intelligence_queries set status=v_decision,reviewed_by=v_user,reviewed_at=now(),reviewer_comment=nullif(trim(p_comment),'')
    where id=p_query_id returning * into v_query;
  update public.intelligence_suggestions set status=case when v_decision='approved' then 'accepted' else 'rejected' end,
    reviewed_by=v_user,reviewed_at=now() where intelligence_query_id=p_query_id and status='draft';

  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_user,'intelligence_response_'||v_decision,'intelligence_query',p_query_id::text,'intelligence',
    jsonb_build_object('status',v_decision,'reviewer_comment',p_comment),
    jsonb_build_object('operational_records_changed',false,'human_decision',true));

  return jsonb_build_object('ok',true,'query_id',p_query_id,'status',v_decision,'operational_records_changed',false);
end $$;

create or replace function public.get_phase10_intelligence_history_v1(p_limit integer default 20)
returns jsonb language sql security definer
set search_path=public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',q.id,'question',q.question,'module_scope',q.module_scope,'answer',q.answer,'status',q.status,
    'regulatory_sources_verified',q.regulatory_sources_verified,'no_evidence',q.no_evidence,
    'human_review_required',q.human_review_required,'confidence',q.confidence,'model',q.model,'created_at',q.created_at,
    'citations',coalesce((select jsonb_agg(jsonb_build_object('citation_id',c.citation_id,'document_title',c.document_title,'source_org',c.source_org,'source_url',c.source_url,'version_label',c.version_label,'effective_date',c.effective_date,'page_number',c.page_number,'section_title',c.section_title,'similarity',c.similarity) order by c.citation_id) from public.intelligence_citations c where c.intelligence_query_id=q.id),'[]'::jsonb),
    'suggestions',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'module_key',s.module_key,'suggestion',s.suggestion,'rationale',s.rationale,'risk_level',s.risk_level,'status',s.status) order by s.created_at) from public.intelligence_suggestions s where s.intelligence_query_id=q.id),'[]'::jsonb)
  ) order by q.created_at desc),'[]'::jsonb)
  from (select * from public.intelligence_queries where requester_user_id=auth.uid() order by created_at desc limit greatest(1,least(p_limit,50))) q;
$$;

revoke all on function public.get_phase10_intelligence_context_v1(jsonb) from public,anon,authenticated;
revoke all on function public.record_phase10_intelligence_response_v1(jsonb) from public,anon,authenticated;
revoke all on function public.review_phase10_intelligence_response_v1(uuid,text,text) from public,anon;
revoke all on function public.get_phase10_intelligence_history_v1(integer) from public,anon;
grant execute on function public.get_phase10_intelligence_context_v1(jsonb) to service_role;
grant execute on function public.record_phase10_intelligence_response_v1(jsonb) to service_role;
grant execute on function public.review_phase10_intelligence_response_v1(uuid,text,text) to authenticated,service_role;
grant execute on function public.get_phase10_intelligence_history_v1(integer) to authenticated,service_role;

comment on table public.intelligence_queries is 'Phase 10 governed AI responses; every response remains a draft until a human decision.';
comment on table public.intelligence_citations is 'Exact regulatory sources used by a Phase 10 intelligence response.';
comment on table public.intelligence_suggestions is 'AI-drafted actions only; acceptance never mutates operational module records.';

notify pgrst,'reload schema';
commit;
