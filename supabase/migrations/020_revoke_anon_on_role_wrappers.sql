-- 020 — Hardening after migration 019 (assurance check, 1 Dec 2026).
-- New functions in the public schema receive EXECUTE for anon by Supabase default
-- privileges. The 12 permission wrappers created in 019 already reject callers
-- without a signed-in role (require_app_permission), but browser roles must not be
-- able to call them anonymously at all. Signed-in access is unchanged.
revoke execute on function public.get_phase10_intelligence_history_v1(integer) from public, anon;
revoke execute on function public.get_phase3_7_workspace_v1() from public, anon;
revoke execute on function public.get_phase8_builder_workspace_v1() from public, anon;
revoke execute on function public.get_phase9_dashboard_v1(uuid, jsonb) from public, anon;
revoke execute on function public.get_secure_upload_context_v1() from public, anon;
revoke execute on function public.publish_form_template_v1(uuid) from public, anon;
revoke execute on function public.publish_workflow_template_v1(uuid) from public, anon;
revoke execute on function public.register_secure_upload_v1(jsonb) from public, anon;
revoke execute on function public.review_phase10_intelligence_response_v1(uuid, text, text) from public, anon;
revoke execute on function public.save_form_template_v1(jsonb) from public, anon;
revoke execute on function public.save_phase9_dashboard_layout_v1(jsonb) from public, anon;
revoke execute on function public.save_workflow_template_v1(jsonb) from public, anon;
