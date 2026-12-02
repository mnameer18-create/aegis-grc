-- 024 — C4: Phase 10 regulatory context ranked by relevance to the question (assurance, 1 Dec 2026).
-- Before: the AI received the 20 most recently updated clauses whatever was asked, including test documents.
-- After: clauses are ranked by full-text relevance to the question (any significant word), then recency;
-- synthetic/legacy test documents are excluded (same rule as get_regulatory_library_v2, migration 022).
-- Only the 'regulatory' section changes; every other section is unchanged from 013.
-- The permission wrapper get_phase10_intelligence_context_v1 (019) is unchanged.

create or replace function public.get_phase10_intelligence_context_core_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_module text:=coalesce(nullif(trim(p_payload->>'module_scope'),''),'all');
  v_entity_type text:=nullif(trim(p_payload->>'entity_type'),'');
  v_entity_id text:=nullif(trim(p_payload->>'entity_id'),'');
  v_question text:=left(nullif(trim(p_payload->>'question'),''),4000);
  v_query tsquery;
begin
  -- Relevance: any significant word of the question may match (OR), ranked by ts_rank.
  if v_question is not null then
    begin
      v_query:=nullif(replace(plainto_tsquery('english',v_question)::text,' & ',' | '),'')::tsquery;
    exception when others then v_query:=null;
    end;
  end if;

  if v_module not in ('all','regulatory','gap_assessment','remediation','evidence','cet','workflow','dashboard') then
    raise exception 'Unsupported intelligence module scope';
  end if;

  return jsonb_build_object(
    'policy',(select to_jsonb(p) from public.ai_policy_settings p where p.scope_key='default'),
    'module_scope',v_module,
    'entity_type',v_entity_type,
    'entity_id',v_entity_id,
    'regulatory',case when v_module in ('all','regulatory','gap_assessment','cet') then coalesce((
      select jsonb_agg(to_jsonb(x) - 'relevance' order by x.relevance desc, x.updated_at desc) from (
        select c.id clause_id,d.title document_title,d.document_code,d.source_org,d.source_url,d.version_label,
          c.clause_number,c.clause_title,c.section_title,c.page_start,c.page_end,c.classification,
          c.requirement_text,c.guidance_text,c.applicability_status,c.review_status,c.updated_at,
          case when v_query is null then 0 else ts_rank(
            to_tsvector('english',coalesce(c.clause_title,'')||' '||coalesce(c.section_title,'')||' '||coalesce(c.requirement_text,'')||' '||coalesce(c.guidance_text,'')),
            v_query) end as relevance
        from public.regulatory_clauses c join public.regulatory_documents d on d.id=c.document_id
        where (v_entity_id is null or c.id::text=v_entity_id or d.id::text=v_entity_id)
          and not (
            coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|AEGIS'
            or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test|controlled .*test|^AEGIS'
          )
        order by relevance desc, c.updated_at desc limit 20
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

revoke all on function public.get_phase10_intelligence_context_core_v1(jsonb) from public, anon, authenticated;
