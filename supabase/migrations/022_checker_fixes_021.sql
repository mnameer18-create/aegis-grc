-- 022 — Checker fixes to migration 021 (assurance review, 1 Dec 2026).
-- 1. create_remediation_from_gap_v1: set severity from the chosen priority. Before, severity fell
--    back to the column default ('medium'), so high/critical gaps were under-escalated by the
--    reminder engine and dashboard (NOV-028).
-- 2. get_regulatory_library_v2: also treat legacy AEGIS / "controlled ... test" documents as test
--    data, and open on a document that has clauses (NOV-029). Logic otherwise unchanged.
-- Privileges are unchanged by CREATE OR REPLACE (authenticated only; anon revoked in 021).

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
           coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|AEGIS'
           or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test|controlled .*test|^AEGIS'
         )
      order by (exists (select 1 from public.regulatory_clauses c0 where c0.document_id = d.id)) desc,
               d.effective_date desc nulls last, d.created_at desc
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
            coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|AEGIS'
            or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test|controlled .*test|^AEGIS'
          ) as is_test_data
        from public.regulatory_documents d
        left join public.regulatory_clauses c on c.document_id = d.id
        where p_include_test
           or not (
             coalesce(d.document_code,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|AEGIS'
             or coalesce(d.title,'') ~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test|controlled .*test|^AEGIS'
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
    priority, severity, status, due_date, created_by
  )
  values(
    p_finding_id, btrim(p_action_title), nullif(btrim(p_action_description),''),
    v_bu.name, v_bu.id,
    p_priority, p_priority, 'open', p_due_date, v_user_id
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
