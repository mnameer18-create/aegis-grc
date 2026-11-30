-- 016 — Assurance findings NOV-001/NOV-003 (A2/A3) and NOV-002 (A4).
-- Applied to aegis-ai-test on 30 Nov 2026 as Supabase migration
-- nov001_nov002_server_only_rpcs_and_append_only_audit.
--
-- Evidence: index.html calls none of these RPCs; n8n calls them with the server
-- (service_role) key; Supabase edge logs show no browser callers.

-- A2/A3: the 17 legacy RPCs become server-only (n8n). Caller-supplied reviewer/approver
-- IDs can no longer be submitted from any browser session.
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef and p.proname in (
      'complete_cet_assessment_v1','create_cet_assessment_v1','create_remediation_action_v1',
      'dispatch_due_reminders_v1','evaluate_remediation_reminders_v1','list_remediation_action_history_v1',
      'map_regulatory_control_v1','record_cet_test_result_v1','request_remediation_extension_v1',
      'review_cet_item_v1','review_remediation_evidence_v1','review_remediation_extension_v1',
      'run_phase7_controlled_test_v1','run_reminder_cycle_v1','seed_phase6_controlled_test_v1',
      'submit_remediation_evidence_v1','verify_remediation_closure_v1')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
    execute format('grant execute on function %s to service_role', r.sig);
  end loop;
end $$;

-- A4: audit_events is append-only. Inserts continue through existing SECURITY DEFINER functions.
create or replace function public.prevent_audit_event_mutation()
returns trigger language plpgsql set search_path = '' as $$
begin
  raise exception 'audit_events is append-only: % is not permitted', tg_op
    using errcode = 'insufficient_privilege';
end $$;

revoke all on function public.prevent_audit_event_mutation() from public, anon, authenticated;

drop trigger if exists audit_events_no_update_delete on public.audit_events;
create trigger audit_events_no_update_delete
  before update or delete on public.audit_events
  for each row execute function public.prevent_audit_event_mutation();

drop trigger if exists audit_events_no_truncate on public.audit_events;
create trigger audit_events_no_truncate
  before truncate on public.audit_events
  for each statement execute function public.prevent_audit_event_mutation();

-- Housekeeping: browser roles never need TRUNCATE/TRIGGER/REFERENCES on business tables.
do $$
declare t record;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('revoke truncate, trigger, references on table public.%I from anon, authenticated', t.tablename);
  end loop;
end $$;
revoke truncate on table public.audit_events from service_role;

comment on table public.audit_events is 'Append-only Noventra source-to-decision audit history. UPDATE/DELETE/TRUNCATE blocked by trigger (NOV-002).';
