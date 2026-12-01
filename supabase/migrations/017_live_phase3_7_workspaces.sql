-- Noventra consolidation: live Phase 3-7 workspaces and authenticated actions.
-- Browser access remains RPC-only. Every mutation derives the actor from auth.uid().

begin;

create or replace function public.get_phase3_7_workspace_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_result jsonb;
begin
  if v_user_id is null then raise exception 'Authentication required'; end if;

  select jsonb_build_object(
    'regulatory', jsonb_build_object(
      'documents', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.effective_date desc nulls last, x.title)
        from (
          select d.id, d.title, d.document_code, d.source_org, d.version_label,
            d.effective_date, d.applicability_status, d.ingestion_status,
            count(c.id)::integer clause_count,
            count(c.id) filter (where c.review_status <> 'confirmed')::integer pending_review_count
          from public.regulatory_documents d
          left join public.regulatory_clauses c on c.document_id = d.id
          group by d.id
          order by d.effective_date desc nulls last, d.title
          limit 100
        ) x
      ), '[]'::jsonb),
      'clauses', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.document_title, x.clause_number)
        from (
          select c.id, c.document_id, d.title document_title, d.document_code,
            c.clause_number, c.clause_title, c.section_title, c.page_start, c.page_end,
            c.classification, c.requirement_text, c.guidance_text,
            c.applicability_status, c.applicability_rationale, c.review_status,
            c.extraction_confidence, c.updated_at
          from public.regulatory_clauses c
          join public.regulatory_documents d on d.id = c.document_id
          order by c.updated_at desc
          limit 200
        ) x
      ), '[]'::jsonb)
    ),
    'gap', jsonb_build_object(
      'assessments', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.created_at desc)
        from (
          select s.*
          from public.gap_assessment_summary_v1 s
          order by s.created_at desc
          limit 100
        ) x
      ), '[]'::jsonb),
      'findings', coalesce((
        select jsonb_agg(to_jsonb(x) order by x.created_at desc)
        from (
          select f.id, f.assessment_id, a.title assessment_title,
            c.clause_number, c.classification, c.requirement_text,
            f.outcome, f.finding_summary, f.gap_description, f.existing_control,
            f.ai_analysis evidence_quote, f.assessor_rationale, f.ai_confidence,
            f.reviewer_comment, f.status, f.reviewed_at, f.created_at
          from public.gap_assessment_findings f
          join public.gap_assessments a on a.id = f.assessment_id
          join public.regulatory_clauses c on c.id = f.regulatory_clause_id
          order by f.created_at desc
          limit 250
        ) x
      ), '[]'::jsonb)
    ),
    'remediation', jsonb_build_object(
      'actions', coalesce((
        select jsonb_agg(
          to_jsonb(a) || jsonb_build_object(
            'evidence', coalesce((select jsonb_agg(to_jsonb(e) order by e.created_at desc)
              from public.evidence_items e where e.action_id = a.action_id), '[]'::jsonb),
            'extensions', coalesce((select jsonb_agg(to_jsonb(x) order by x.requested_at desc)
              from public.remediation_date_extensions x where x.action_id = a.action_id), '[]'::jsonb)
          ) order by a.updated_at desc
        )
        from (select * from public.remediation_action_summary_v1 order by updated_at desc limit 150) a
      ), '[]'::jsonb)
    ),
    'reminders', jsonb_build_object(
      'queue', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc)
        from (select * from public.reminder_engine_dashboard_v1 order by created_at desc limit 200) x), '[]'::jsonb),
      'rules', coalesce((select jsonb_agg(to_jsonb(r) order by r.escalation_level, r.trigger_offset_days)
        from public.escalation_rules r
        where r.module_key = 'compliance' and r.entity_type = 'remediation_action' and r.is_active), '[]'::jsonb)
    ),
    'cet', jsonb_build_object(
      'assessments', coalesce((select jsonb_agg(to_jsonb(x) order by x.updated_at desc)
        from (select * from public.cet_dashboard_v1 order by updated_at desc limit 100) x), '[]'::jsonb),
      'items', coalesce((
        select jsonb_agg(
          to_jsonb(x) || jsonb_build_object(
            'evidence', coalesce((select jsonb_agg(to_jsonb(e) order by e.submitted_at desc)
              from public.cet_evidence_items e where e.cet_item_id = x.id), '[]'::jsonb)
          ) order by x.assessment_created_at desc, x.item_order
        )
        from (
          select i.id, i.cet_assessment_id, a.title assessment_title, a.status assessment_status,
            a.created_at assessment_created_at, i.item_order, i.question, i.regulatory_clause_id,
            c.clause_number, c.classification, c.requirement_text, i.control_id,
            cc.control_code, cc.control_title, cc.control_frequency,
            i.test_frequency, i.methodology, i.sample_size, i.expected_result,
            i.actual_result, i.effectiveness_rating, i.assessor_comment,
            i.review_status, i.reviewer_comment, i.tested_at, i.reviewed_at,
            ra.id remediation_action_id
          from public.cet_items i
          join public.cet_assessments a on a.id = i.cet_assessment_id
          left join public.regulatory_clauses c on c.id = i.regulatory_clause_id
          left join public.compliance_controls cc on cc.id = i.control_id
          left join public.remediation_actions ra on ra.cet_item_id = i.id
          order by a.created_at desc, i.item_order
          limit 250
        ) x
      ), '[]'::jsonb)
    ),
    'loaded_at', now()
  ) into v_result;

  return v_result;
end;
$$;

create or replace function public.review_regulatory_clause_live_v1(
  p_clause_id uuid,
  p_review_status text,
  p_applicability_status text,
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
begin
  if v_user_id is null then raise exception 'Authentication required'; end if;
  p_review_status := lower(btrim(p_review_status));
  p_applicability_status := lower(btrim(p_applicability_status));
  if p_review_status not in ('confirmed','rejected') then raise exception 'Invalid review status'; end if;
  if p_applicability_status not in ('applicable','partially_applicable','not_applicable') then
    raise exception 'Invalid applicability status';
  end if;

  select * into v_before from public.regulatory_clauses where id = p_clause_id for update;
  if not found then raise exception 'Regulatory clause not found'; end if;

  update public.regulatory_clauses
  set review_status = p_review_status,
      applicability_status = p_applicability_status,
      applicability_rationale = nullif(btrim(p_rationale),''),
      reviewed_by = v_user_id,
      reviewed_at = now(),
      updated_at = now()
  where id = p_clause_id
  returning * into v_after;

  insert into public.audit_events(actor_user_id, actor_type, action, entity_type, entity_id, module_key, before_state, after_state)
  values(v_user_id, 'reviewer', 'regulatory_clause_' || p_review_status, 'regulatory_clause', p_clause_id::text,
    'compliance_regulatory', to_jsonb(v_before), to_jsonb(v_after));

  return jsonb_build_object('ok',true,'clause_id',p_clause_id,'review_status',p_review_status,
    'applicability_status',p_applicability_status);
end;
$$;

create or replace function public.review_gap_finding_live_v1(p_finding_id uuid, p_outcome text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.review_gap_assessment_finding_v1(p_finding_id, p_outcome, p_comment);
end;
$$;

create or replace function public.review_remediation_evidence_live_v1(p_evidence_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.review_remediation_evidence_v1(p_evidence_id, p_decision, p_comment, auth.uid());
end;
$$;

create or replace function public.request_remediation_extension_live_v1(p_action_id uuid, p_requested_due_date date, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.request_remediation_extension_v1(p_action_id, p_requested_due_date, p_reason, auth.uid());
end;
$$;

create or replace function public.review_remediation_extension_live_v1(p_extension_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.review_remediation_extension_v1(p_extension_id, p_decision, p_comment, auth.uid());
end;
$$;

create or replace function public.verify_remediation_closure_live_v1(p_action_id uuid, p_comment text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.verify_remediation_closure_v1(p_action_id, p_comment, auth.uid());
end;
$$;

create or replace function public.record_cet_test_result_live_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.record_cet_test_result_v1(coalesce(p_payload,'{}'::jsonb) || jsonb_build_object('tested_by',auth.uid()));
end;
$$;

create or replace function public.review_cet_item_live_v1(p_cet_item_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.review_cet_item_v1(p_cet_item_id, p_decision, p_comment, auth.uid());
end;
$$;

create or replace function public.complete_cet_assessment_live_v1(p_assessment_id uuid, p_comment text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  return public.complete_cet_assessment_v1(p_assessment_id, auth.uid(), p_comment);
end;
$$;

revoke all on function public.get_phase3_7_workspace_v1() from public, anon, authenticated;
revoke all on function public.review_regulatory_clause_live_v1(uuid,text,text,text) from public, anon, authenticated;
revoke all on function public.review_gap_finding_live_v1(uuid,text,text) from public, anon, authenticated;
revoke all on function public.review_remediation_evidence_live_v1(uuid,text,text) from public, anon, authenticated;
revoke all on function public.request_remediation_extension_live_v1(uuid,date,text) from public, anon, authenticated;
revoke all on function public.review_remediation_extension_live_v1(uuid,text,text) from public, anon, authenticated;
revoke all on function public.verify_remediation_closure_live_v1(uuid,text) from public, anon, authenticated;
revoke all on function public.record_cet_test_result_live_v1(jsonb) from public, anon, authenticated;
revoke all on function public.review_cet_item_live_v1(uuid,text,text) from public, anon, authenticated;
revoke all on function public.complete_cet_assessment_live_v1(uuid,text) from public, anon, authenticated;

grant execute on function public.get_phase3_7_workspace_v1() to authenticated;
grant execute on function public.review_regulatory_clause_live_v1(uuid,text,text,text) to authenticated;
grant execute on function public.review_gap_finding_live_v1(uuid,text,text) to authenticated;
grant execute on function public.review_remediation_evidence_live_v1(uuid,text,text) to authenticated;
grant execute on function public.request_remediation_extension_live_v1(uuid,date,text) to authenticated;
grant execute on function public.review_remediation_extension_live_v1(uuid,text,text) to authenticated;
grant execute on function public.verify_remediation_closure_live_v1(uuid,text) to authenticated;
grant execute on function public.record_cet_test_result_live_v1(jsonb) to authenticated;
grant execute on function public.review_cet_item_live_v1(uuid,text,text) to authenticated;
grant execute on function public.complete_cet_assessment_live_v1(uuid,text) to authenticated;

comment on function public.get_phase3_7_workspace_v1() is
  'Authenticated live workspace payload for Noventra Phases 3-7. Browser roles receive data only through this RPC.';

notify pgrst, 'reload schema';
commit;
