-- 021 — Reg Library and Gap Assessment product cleanup.
-- Owner-approved 1 Dec 2026. Independent checker review required before phases are marked complete.
-- Browser access remains RPC-only; every browser-callable function checks role permission first.

begin;

-- New action permission for confirmed gap findings -> remediation.
insert into public.role_permissions(role, permission)
values
  ('head_compliance','finding_create'),
  ('compliance_manager','finding_create'),
  ('compliance_executive','finding_create')
on conflict do nothing;

-- Document-first regulatory library.
create or replace function public.get_regulatory_library_v2(
  p_document_id uuid default null,
  p_include_test boolean default false
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_selected uuid;
begin
  perform public.require_app_permission('page:regulatory');

  select coalesce(
    p_document_id,
    (
      select d.id
      from public.regulatory_documents d
      where p_include_test
         or not (
           coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST'
           or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test'
         )
      order by d.effective_date desc nulls last, d.created_at desc
      limit 1
    )
  ) into v_selected;

  return jsonb_build_object(
    'selected_document_id', v_selected,
    'documents', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.effective_date desc nulls last, x.title)
      from (
        select
          d.id,
          d.title,
          d.document_code,
          d.source_org,
          d.document_type,
          d.version_label,
          d.publication_date,
          d.effective_date,
          d.status,
          d.applicability_status,
          d.ingestion_status,
          d.file_name,
          d.storage_path,
          count(c.id)::integer as clause_count,
          count(c.id) filter (where c.review_status <> 'confirmed')::integer as pending_review_count,
          (
            coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST'
            or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test'
          ) as is_test_data
        from public.regulatory_documents d
        left join public.regulatory_clauses c on c.document_id = d.id
        where p_include_test
           or not (
             coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST'
             or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test'
           )
        group by d.id
      ) x
    ), '[]'::jsonb),
    'clauses', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.sort_key, x.clause_number)
      from (
        select
          c.id,
          c.document_id,
          c.document_version_id,
          d.title as document_title,
          d.document_code,
          coalesce(v.version_label, d.version_label) as version_label,
          c.clause_number,
          c.clause_title,
          c.section_title,
          c.page_start,
          c.page_end,
          c.classification,
          c.requirement_text,
          c.guidance_text,
          c.applicability_status,
          c.applicability_rationale,
          c.review_status,
          c.extraction_confidence,
          c.reviewed_by,
          c.reviewed_at,
          c.updated_at,
          c.metadata,
          regexp_replace(c.clause_number, '[^0-9.]', '', 'g') as sort_key
        from public.regulatory_clauses c
        join public.regulatory_documents d on d.id = c.document_id
        left join public.regulatory_document_versions v on v.id = c.document_version_id
        where c.document_id = v_selected
      ) x
    ), '[]'::jsonb)
  );
end
$$;

-- Audited clause review with reviewer-controlled S/G correction.
create or replace function public.review_regulatory_clause_v2(
  p_clause_id uuid,
  p_review_status text,
  p_applicability_status text,
  p_classification text,
  p_rationale text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_before public.regulatory_clauses%rowtype;
  v_after public.regulatory_clauses%rowtype;
  v_reason text := nullif(btrim(p_rationale),'');
begin
  perform public.require_app_permission('clause_review');

  p_review_status := lower(btrim(p_review_status));
  p_applicability_status := lower(btrim(p_applicability_status));
  p_classification := case
    when upper(btrim(p_classification)) in ('S','G') then upper(btrim(p_classification))
    else 'unclassified'
  end;

  if p_review_status not in ('confirmed','rejected') then
    raise exception 'Invalid review decision';
  end if;
  if p_applicability_status not in ('applicable','partially_applicable','not_applicable') then
    raise exception 'Invalid applicability decision';
  end if;

  select * into v_before
  from public.regulatory_clauses
  where id = p_clause_id
  for update;

  if not found then raise exception 'Regulatory clause not found'; end if;

  if v_before.classification is distinct from p_classification and v_reason is null then
    raise exception 'A rationale is required when changing S/G classification';
  end if;
  if p_applicability_status = 'not_applicable' and v_reason is null then
    raise exception 'A rationale is required when marking a clause not applicable';
  end if;

  update public.regulatory_clauses
  set review_status = p_review_status,
      applicability_status = p_applicability_status,
      classification = p_classification,
      applicability_rationale = v_reason,
      reviewed_by = v_user_id,
      reviewed_at = now(),
      updated_at = now()
  where id = p_clause_id
  returning * into v_after;

  insert into public.audit_events(
    actor_user_id, actor_type, action, entity_type, entity_id, module_key,
    before_state, after_state, metadata
  )
  values(
    v_user_id, 'reviewer', 'regulatory_clause_reviewed',
    'regulatory_clause', p_clause_id::text, 'compliance_regulatory',
    to_jsonb(v_before), to_jsonb(v_after),
    jsonb_build_object(
      'classification_changed', v_before.classification is distinct from v_after.classification,
      'previous_classification', v_before.classification,
      'new_classification', v_after.classification
    )
  );

  return jsonb_build_object(
    'ok', true,
    'clause_id', p_clause_id,
    'review_status', v_after.review_status,
    'applicability_status', v_after.applicability_status,
    'classification', v_after.classification
  );
end
$$;

-- Assessment-first gap workspace with regulatory/internal source traceability.
create or replace function public.get_gap_assessment_workspace_v2(
  p_assessment_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_selected uuid;
begin
  perform public.require_app_permission('page:gap');

  select coalesce(
    p_assessment_id,
    (select a.id from public.gap_assessments a order by a.created_at desc limit 1)
  ) into v_selected;

  return jsonb_build_object(
    'selected_assessment_id', v_selected,
    'assessments', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc)
      from (
        select
          a.id as assessment_id,
          a.title,
          a.status,
          case
            when exists (
              select 1 from public.gap_assessment_findings f
              where f.assessment_id = a.id
                and coalesce(f.status,'draft') not in ('confirmed','remediated')
            ) then 'pending_review'
            else a.status
          end as display_status,
          a.overall_outcome,
          a.scope,
          a.business_unit,
          a.due_date,
          a.created_at,
          d.id as regulatory_document_id,
          d.title as regulatory_document_title,
          d.document_code,
          coalesce(v.version_label,d.version_label) as regulatory_version,
          count(f.id)::integer as finding_count,
          count(f.id) filter (
            where coalesce(f.status,'draft') not in ('confirmed','remediated')
          )::integer as pending_review_count
        from public.gap_assessments a
        join public.regulatory_documents d on d.id = a.regulatory_document_id
        left join public.regulatory_document_versions v on v.id = a.regulatory_document_version_id
        left join public.gap_assessment_findings f on f.assessment_id = a.id
        group by a.id,d.id,v.version_label
      ) x
    ), '[]'::jsonb),
    'findings', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.clause_number, x.created_at)
      from (
        select
          f.id,
          f.assessment_id,
          f.regulatory_clause_id,
          f.internal_document_section_id,
          f.outcome,
          f.ai_proposed_outcome,
          f.finding_summary,
          f.gap_description,
          f.existing_control,
          f.assessor_rationale,
          f.ai_analysis,
          f.ai_confidence,
          f.reviewer_comment,
          f.reviewed_by,
          f.reviewed_at,
          f.status,
          f.created_at,
          (select ra.id from public.remediation_actions ra where ra.finding_id = f.id order by ra.created_at desc limit 1) as remediation_action_id,
          (f.ai_proposed_outcome is not null and f.outcome is distinct from f.ai_proposed_outcome) as ai_outcome_overridden,
          c.clause_number,
          c.classification,
          c.requirement_text,
          c.section_title as regulatory_section,
          c.page_start as regulatory_page_start,
          c.page_end as regulatory_page_end,
          d.title as regulatory_document_title,
          d.document_code as regulatory_document_code,
          coalesce(rv.version_label,d.version_label) as regulatory_version,
          i.title as internal_document_title,
          i.document_code as internal_document_code,
          i.version_label as internal_version,
          s.section_number as internal_section_number,
          s.section_title as internal_section_title,
          s.page_start as internal_page_start,
          s.page_end as internal_page_end,
          s.content as internal_source_text
        from public.gap_assessment_findings f
        join public.gap_assessments a on a.id = f.assessment_id
        join public.regulatory_clauses c on c.id = f.regulatory_clause_id
        join public.regulatory_documents d on d.id = c.document_id
        left join public.regulatory_document_versions rv on rv.id = c.document_version_id
        left join public.internal_document_sections s on s.id = f.internal_document_section_id
        left join public.internal_documents i on i.id = s.internal_document_id
        where f.assessment_id = v_selected
      ) x
    ), '[]'::jsonb),
    'internal_documents', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.title)
      from (
        select distinct i.id, i.title, i.document_code, i.version_label, i.document_type,
          i.owner_business_unit, i.status
        from public.gap_assessment_sources gs
        join public.internal_documents i on i.id = gs.internal_document_id
        where gs.assessment_id = v_selected
      ) x
    ), '[]'::jsonb),
    'business_units', coalesce((
      select jsonb_agg(jsonb_build_object('id',b.id,'code',b.code,'name',b.name) order by b.name)
      from public.business_units b where b.is_active
    ), '[]'::jsonb)
  );
end
$$;

-- Reviewer decision wrapper that enforces rationale on AI override.
create or replace function public.review_gap_finding_v2(
  p_finding_id uuid,
  p_outcome text,
  p_rationale text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ai text;
  v_reason text := nullif(btrim(p_rationale),'');
begin
  perform public.require_app_permission('gap_review');

  p_outcome := lower(btrim(p_outcome));
  if p_outcome not in ('compliant','partially_compliant','non_compliant','not_applicable') then
    raise exception 'Invalid gap assessment decision';
  end if;

  select ai_proposed_outcome into v_ai
  from public.gap_assessment_findings
  where id = p_finding_id;

  if not found then raise exception 'Gap finding not found'; end if;

  if v_ai is not null and p_outcome is distinct from v_ai and v_reason is null then
    raise exception 'A written rationale is required when overriding the AI proposed outcome';
  end if;

  return public.review_gap_finding_live_v1(p_finding_id, p_outcome, v_reason);
end
$$;

-- Convert a confirmed material gap into an owned remediation action.
create or replace function public.create_remediation_from_gap_v1(
  p_finding_id uuid,
  p_business_unit_id uuid,
  p_action_title text,
  p_action_description text,
  p_due_date date,
  p_priority text default 'medium'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_finding public.gap_assessment_findings%rowtype;
  v_bu public.business_units%rowtype;
  v_action public.remediation_actions%rowtype;
begin
  perform public.require_app_permission('finding_create');

  select * into v_finding
  from public.gap_assessment_findings
  where id = p_finding_id
  for update;

  if not found then raise exception 'Gap finding not found'; end if;
  if coalesce(v_finding.status,'') not in ('confirmed','remediated') then
    raise exception 'Confirm the gap finding before assigning remediation';
  end if;
  if v_finding.outcome not in ('partially_compliant','non_compliant') then
    raise exception 'Only partially compliant or non-compliant findings can be opened for remediation';
  end if;

  if exists (
    select 1 from public.remediation_actions a
    where a.finding_id = p_finding_id and a.status <> 'cancelled'
  ) then
    raise exception 'A remediation action already exists for this finding';
  end if;

  select * into v_bu
  from public.business_units
  where id = p_business_unit_id and is_active;

  if not found then raise exception 'Select a valid Business Unit'; end if;

  p_priority := lower(btrim(coalesce(p_priority,'medium')));
  if p_priority not in ('low','medium','high','critical') then
    raise exception 'Invalid remediation priority';
  end if;
  if nullif(btrim(p_action_title),'') is null then
    raise exception 'Action title is required';
  end if;
  if p_due_date is null or p_due_date < current_date then
    raise exception 'Due date must be today or later';
  end if;

  insert into public.remediation_actions(
    finding_id, action_title, action_description,
    owner_business_unit, owner_business_unit_id,
    priority, status, due_date, created_by
  )
  values(
    p_finding_id, btrim(p_action_title), nullif(btrim(p_action_description),''),
    v_bu.name, v_bu.id,
    p_priority, 'open', p_due_date, v_user_id
  )
  returning * into v_action;

  -- Keep the confirmed gap finding intact. Creating an action starts remediation; it does not mean the gap is remediated.

  insert into public.audit_events(
    actor_user_id, actor_type, action, entity_type, entity_id, module_key, after_state, metadata
  )
  values(
    v_user_id, 'user', 'remediation_created_from_gap',
    'remediation_action', v_action.id::text, 'compliance_remediation',
    to_jsonb(v_action),
    jsonb_build_object('finding_id',p_finding_id,'business_unit_id',v_bu.id)
  );

  return jsonb_build_object(
    'ok', true,
    'action_id', v_action.id,
    'finding_id', p_finding_id,
    'business_unit', v_bu.name,
    'status', v_action.status
  );
end
$$;

-- Supabase grants EXECUTE to PUBLIC by default; explicitly close anonymous access.
revoke execute on function public.get_regulatory_library_v2(uuid,boolean) from public, anon;
revoke execute on function public.review_regulatory_clause_v2(uuid,text,text,text,text) from public, anon;
revoke execute on function public.get_gap_assessment_workspace_v2(uuid) from public, anon;
revoke execute on function public.review_gap_finding_v2(uuid,text,text) from public, anon;
revoke execute on function public.create_remediation_from_gap_v1(uuid,uuid,text,text,date,text) from public, anon;

grant execute on function public.get_regulatory_library_v2(uuid,boolean) to authenticated;
grant execute on function public.review_regulatory_clause_v2(uuid,text,text,text,text) to authenticated;
grant execute on function public.get_gap_assessment_workspace_v2(uuid) to authenticated;
grant execute on function public.review_gap_finding_v2(uuid,text,text) to authenticated;
grant execute on function public.create_remediation_from_gap_v1(uuid,uuid,text,text,date,text) to authenticated;

comment on function public.get_regulatory_library_v2(uuid,boolean) is
  'Document-first regulatory library with exact source clauses, test-data labelling and source traceability.';
comment on function public.review_regulatory_clause_v2(uuid,text,text,text,text) is
  'Permission-gated clause review including audited S/G classification correction.';
comment on function public.get_gap_assessment_workspace_v2(uuid) is
  'Compliance-only gap workspace exposing AI verdict, reviewer decision and both regulatory/internal source traceability.';
comment on function public.review_gap_finding_v2(uuid,text,text) is
  'Permission-gated human gap decision; rationale required when overriding AI.';
comment on function public.create_remediation_from_gap_v1(uuid,uuid,text,text,date,text) is
  'Permission-gated conversion of a confirmed material gap into an assigned remediation action.';

notify pgrst, 'reload schema';
commit;
