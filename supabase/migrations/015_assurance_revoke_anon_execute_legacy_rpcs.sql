-- 015 — Assurance finding NOV-001 (step A1). Applied to aegis-ai-test on 30 Nov 2026
-- as Supabase migration 20261130151522_nov001_revoke_anon_execute_legacy_rpcs.
-- Removes unauthenticated (anon/public) EXECUTE from 17 SECURITY DEFINER RPCs that had
-- no caller check. Superseded in part by 016, which makes them server-only.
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
    execute format('grant execute on function %s to authenticated, service_role', r.sig);
    execute format('revoke execute on function %s from public, anon', r.sig);
  end loop;
end $$;
