-- 018 — Assurance gate v0.9.1 conditions G1–G3 (findings NOV-020, NOV-021, NOV-022).
-- Approved by owner 1 Dec 2026. Applied as a Supabase migration.
--
-- G1  Maker-checker enforced in the database, whichever path makes the change
--     (app wrappers or n8n): a reviewer must be identified and must differ from
--     the tester / requester / submitter.
-- G2  Gap-finding review audit event records the reviewer (auth.uid()) and the
--     finding's state before the decision.
-- G3  The AI-proposed gap outcome is stored in its own column and can never be
--     overwritten by the reviewer's decision.


-- ---------------------------------------------------------------------------
-- G1 — segregation of duties
-- ---------------------------------------------------------------------------
create or replace function public.enforce_maker_checker()
returns trigger language plpgsql set search_path = '' as $$
declare
  v_maker uuid;
  v_maker_label text;
  v_reviewing boolean;
begin
  if tg_table_name = 'cet_items' then
    v_reviewing := new.review_status in ('confirmed','returned')
                   and old.review_status is distinct from new.review_status;
    v_maker := new.tested_by;       v_maker_label := 'tester';
  elsif tg_table_name = 'cet_evidence_items' then
    v_reviewing := new.review_status in ('approved','rejected')
                   and old.review_status is distinct from new.review_status;
    v_maker := new.submitted_by;    v_maker_label := 'evidence submitter';
  elsif tg_table_name = 'remediation_date_extensions' then
    v_reviewing := new.status in ('approved','rejected')
                   and old.status is distinct from new.status;
    v_maker := new.requested_by;    v_maker_label := 'requester';
  elsif tg_table_name = 'evidence_items' then
    v_reviewing := new.review_status in ('approved','rejected')
                   and old.review_status is distinct from new.review_status;
    v_maker := new.uploaded_by;     v_maker_label := 'evidence submitter';
  else
    return new;
  end if;

  if not v_reviewing then return new; end if;

  if new.reviewed_by is null then
    raise exception 'Segregation of duties: the reviewer must be identified'
      using errcode = 'check_violation';
  end if;
  if v_maker is null then
    raise exception 'Segregation of duties: the % is not recorded, so independent review cannot be verified', v_maker_label
      using errcode = 'check_violation';
  end if;
  if new.reviewed_by = v_maker then
    raise exception 'Segregation of duties: the % cannot review their own work', v_maker_label
      using errcode = 'check_violation';
  end if;
  return new;
end $$;

revoke all on function public.enforce_maker_checker() from public, anon, authenticated;

drop trigger if exists cet_items_maker_checker on public.cet_items;
create trigger cet_items_maker_checker before update on public.cet_items
  for each row execute function public.enforce_maker_checker();

drop trigger if exists cet_evidence_items_maker_checker on public.cet_evidence_items;
create trigger cet_evidence_items_maker_checker before update on public.cet_evidence_items
  for each row execute function public.enforce_maker_checker();

drop trigger if exists remediation_date_extensions_maker_checker on public.remediation_date_extensions;
create trigger remediation_date_extensions_maker_checker before update on public.remediation_date_extensions
  for each row execute function public.enforce_maker_checker();

drop trigger if exists evidence_items_maker_checker on public.evidence_items;
create trigger evidence_items_maker_checker before update on public.evidence_items
  for each row execute function public.enforce_maker_checker();

-- ---------------------------------------------------------------------------
-- G3 — preserve the AI-proposed gap outcome
-- ---------------------------------------------------------------------------
alter table public.gap_assessment_findings
  add column if not exists ai_proposed_outcome text;

alter table public.gap_assessment_findings
  drop constraint if exists gap_assessment_findings_ai_proposed_outcome_check;
alter table public.gap_assessment_findings
  add constraint gap_assessment_findings_ai_proposed_outcome_check
  check (ai_proposed_outcome is null or ai_proposed_outcome in
    ('compliant','partially_compliant','non_compliant','not_applicable','not_assessed'));

-- Backfill: findings not yet confirmed still hold the AI's outcome.
-- Findings confirmed before this migration (3 on 1 Dec 2026) stay NULL:
-- their AI outcome was overwritten and is not recoverable from the audit trail.
update public.gap_assessment_findings
   set ai_proposed_outcome = outcome
 where ai_proposed_outcome is null and status <> 'confirmed';

comment on column public.gap_assessment_findings.ai_proposed_outcome is
  'Outcome proposed by the AI gap engine, captured at creation and never changed. NULL = not captured (finding confirmed before migration 018). The reviewer''s final decision is in outcome.';

create or replace function public.preserve_ai_proposed_outcome()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.ai_proposed_outcome := coalesce(new.ai_proposed_outcome, new.outcome);
  else
    new.ai_proposed_outcome := old.ai_proposed_outcome;
  end if;
  return new;
end $$;

revoke all on function public.preserve_ai_proposed_outcome() from public, anon, authenticated;

drop trigger if exists gap_findings_preserve_ai_outcome on public.gap_assessment_findings;
create trigger gap_findings_preserve_ai_outcome
  before insert or update on public.gap_assessment_findings
  for each row execute function public.preserve_ai_proposed_outcome();

-- ---------------------------------------------------------------------------
-- G2 — gap-finding review audit records actor and before-state
-- ---------------------------------------------------------------------------
create or replace function public.review_gap_assessment_finding_v1(p_finding_id uuid, p_outcome text, p_comment text default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_before public.gap_assessment_findings%rowtype;
  v_after public.gap_assessment_findings%rowtype;
  v_assessment_id uuid;
  v_remaining integer;
  v_overall text;
begin
  p_outcome := lower(p_outcome);
  if p_outcome not in ('compliant','partially_compliant','non_compliant','not_applicable') then
    raise exception 'invalid reviewer outcome';
  end if;

  select * into v_before from public.gap_assessment_findings where id = p_finding_id for update;
  if not found then raise exception 'finding not found'; end if;

  update public.gap_assessment_findings
     set outcome=p_outcome, reviewer_comment=nullif(btrim(p_comment),''),
         reviewed_by=auth.uid(), reviewed_at=now(), status='confirmed', updated_at=now()
   where id=p_finding_id
   returning * into v_after;
  v_assessment_id := v_after.assessment_id;

  select count(*)::integer into v_remaining
    from public.gap_assessment_findings
   where assessment_id=v_assessment_id and status<>'confirmed';

  select case
    when count(*) filter(where outcome='non_compliant')>0 then 'non_compliant'
    when count(*) filter(where outcome='partially_compliant')>0 then 'partially_compliant'
    when count(*) filter(where outcome='compliant')>0 then 'compliant'
    when count(*) filter(where outcome='not_applicable')=count(*) then 'not_applicable'
    else 'not_assessed' end
    into v_overall
  from public.gap_assessment_findings where assessment_id=v_assessment_id;

  update public.gap_assessments
     set overall_outcome=v_overall,
         status=case when v_remaining=0 then 'approved' else 'pending_review' end,
         approved_at=case when v_remaining=0 then now() else approved_at end,
         approved_by=case when v_remaining=0 then auth.uid() else approved_by end,
         updated_at=now()
   where id=v_assessment_id;

  insert into public.audit_events (
    actor_user_id, actor_type, action, entity_type, entity_id, module_key, before_state, after_state, metadata
  ) values (
    auth.uid(), 'reviewer', 'gap_finding_confirmed', 'gap_assessment_finding', p_finding_id::text,
    'compliance_gap_assessment',
    jsonb_build_object('outcome',v_before.outcome,'status',v_before.status,
      'ai_proposed_outcome',v_before.ai_proposed_outcome,'reviewer_comment',v_before.reviewer_comment,
      'reviewed_by',v_before.reviewed_by,'reviewed_at',v_before.reviewed_at),
    jsonb_build_object('outcome',v_after.outcome,'status',v_after.status,
      'ai_proposed_outcome',v_after.ai_proposed_outcome,'reviewer_comment',v_after.reviewer_comment,
      'reviewed_by',v_after.reviewed_by,'reviewed_at',v_after.reviewed_at,
      'assessment_id',v_assessment_id,'remaining',v_remaining),
    jsonb_build_object('source','review_gap_assessment_finding_v1',
      'ai_outcome_overridden', v_after.ai_proposed_outcome is not null and v_after.ai_proposed_outcome <> v_after.outcome)
  );

  return jsonb_build_object('ok',true,'finding_id',p_finding_id,
    'assessment_id',v_assessment_id,'outcome',p_outcome,
    'ai_proposed_outcome',v_after.ai_proposed_outcome,
    'assessment_status',case when v_remaining=0 then 'approved' else 'pending_review' end,
    'remaining_reviews',v_remaining,'overall_outcome',v_overall);
end;
$$;

-- Unchanged privileges: workflow function stays server-only; the app uses review_gap_finding_live_v1.
revoke all on function public.review_gap_assessment_finding_v1(uuid, text, text) from public, anon, authenticated;
grant execute on function public.review_gap_assessment_finding_v1(uuid, text, text) to service_role;

