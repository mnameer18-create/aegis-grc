-- 019 — Roles, permissions and Business Unit scoping (Phase 12 foundation).
-- Approved by owner 1 Dec 2026. Applied as a Supabase migration.
--
-- * business_units seeded (Operations, Customer Care, Compliance, Technology);
--   remediation actions linked to them by id.
-- * user_roles: one active role per user; Business Unit roles carry a unit.
-- * role_permissions: the single permission matrix used by the database AND the app
--   (get_my_access_v1). Pages are "page:<key>", actions are plain keys.
-- * Every browser-callable RPC now checks permission first. Existing functions whose
--   logic is unchanged were renamed to *_core_v1 (body untouched, see migrations
--   010–013 and 017 for their source) and are no longer callable by browser roles;
--   a permission-checking wrapper now carries the original name.
-- * Business Unit roles only receive their own unit's remediation actions and reminders;
--   gap assessments and CET are Compliance-only.
-- * Admin RPCs to list users and assign roles, audited. The admin cannot change their own role.

-- ---------------------------------------------------------------------------
-- 1. Business Units
-- ---------------------------------------------------------------------------
insert into public.business_units (code, name, description)
select v.code, v.name, v.description
from (values
  ('OPS',  'Operations',    'Operations Business Unit'),
  ('CC',   'Customer Care', 'Customer Care Business Unit'),
  ('COMP', 'Compliance',    'Compliance (second line)'),
  ('TECH', 'Technology',    'Technology Business Unit')
) v(code, name, description)
where not exists (select 1 from public.business_units b where b.code = v.code);

-- Align legacy text with the Business Unit master, then link by id.
update public.remediation_actions set owner_business_unit = 'Customer Care'
 where owner_business_unit = 'Customer Operations';

update public.remediation_actions a
   set owner_business_unit_id = b.id
  from public.business_units b
 where a.owner_business_unit_id is null
   and lower(a.owner_business_unit) in (lower(b.name), lower(b.code));

create or replace function public.link_remediation_business_unit()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.owner_business_unit_id is null and new.owner_business_unit is not null then
    select b.id into new.owner_business_unit_id
      from public.business_units b
     where lower(new.owner_business_unit) in (lower(b.name), lower(b.code))
     limit 1;
  end if;
  return new;
end $$;
revoke all on function public.link_remediation_business_unit() from public, anon, authenticated;

drop trigger if exists remediation_actions_link_business_unit on public.remediation_actions;
create trigger remediation_actions_link_business_unit
  before insert or update of owner_business_unit, owner_business_unit_id on public.remediation_actions
  for each row execute function public.link_remediation_business_unit();

-- ---------------------------------------------------------------------------
-- 2. Roles and permission matrix
-- ---------------------------------------------------------------------------
create table if not exists public.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in
    ('admin','head_compliance','compliance_manager','compliance_executive','bu_head','bu_maker')),
  business_unit_id uuid references public.business_units(id),
  is_active boolean not null default true,
  assigned_by uuid,
  assigned_at timestamptz not null default now(),
  constraint user_roles_business_unit_scope check (
    (role in ('bu_head','bu_maker')) = (business_unit_id is not null))
);
alter table public.user_roles enable row level security;
revoke all on table public.user_roles from public, anon, authenticated;
comment on table public.user_roles is 'One active Noventra role per user. Business Unit roles are scoped to a unit. Changed only through admin_set_user_role_v1 (audited).';

create table if not exists public.role_permissions (
  role text not null,
  permission text not null,
  primary key (role, permission)
);
alter table public.role_permissions enable row level security;
revoke all on table public.role_permissions from public, anon, authenticated;
comment on table public.role_permissions is 'Permission matrix. "page:*" = screens, other keys = actions. Read by the database checks and by get_my_access_v1.';

delete from public.role_permissions;
insert into public.role_permissions (role, permission)
select r, p from (values
  -- System Administrator: users, configuration, build audit. No compliance decisions.
  ('admin', array['page:users','page:builder','page:audit','admin_users','builder_edit']),
  -- Head of Compliance: sees everything; backup approver.
  ('head_compliance', array['page:home','page:regulatory','page:gap','page:remediation','page:reminders','page:cet','page:builder','page:ai','page:reports','page:audit',
     'regulatory_upload','internal_upload','clause_review','gap_review','evidence_review','extension_review','closure_verify',
     'cet_review','cet_complete','intelligence_ask','intelligence_review','builder_edit','builder_publish']),
  -- Compliance Manager: approver.
  ('compliance_manager', array['page:home','page:regulatory','page:gap','page:remediation','page:reminders','page:cet','page:builder','page:ai','page:reports','page:audit',
     'regulatory_upload','internal_upload','clause_review','gap_review','evidence_review','extension_review','closure_verify',
     'cet_review','cet_complete','intelligence_ask','intelligence_review','builder_edit','builder_publish']),
  -- Compliance Executive: reviewer and tester.
  ('compliance_executive', array['page:home','page:regulatory','page:gap','page:remediation','page:reminders','page:cet','page:ai','page:reports',
     'regulatory_upload','internal_upload','clause_review','gap_review','evidence_upload','evidence_review','extension_request',
     'cet_test','cet_review','intelligence_ask']),
  -- Head of Business Unit: view own unit only.
  ('bu_head', array['page:remediation','page:reminders','page:regulatory']),
  -- Business Unit maker: submit for own unit.
  ('bu_maker', array['page:remediation','page:reminders','page:regulatory','evidence_upload','extension_request'])
) m(r, perms), unnest(m.perms) p;

-- ---------------------------------------------------------------------------
-- 3. Access helpers (internal; called from SECURITY DEFINER functions)
-- ---------------------------------------------------------------------------
create or replace function public.current_app_role()
returns text language sql stable security definer set search_path = '' as $$
  select r.role from public.user_roles r where r.user_id = auth.uid() and r.is_active
$$;

create or replace function public.current_app_bu()
returns uuid language sql stable security definer set search_path = '' as $$
  select r.business_unit_id from public.user_roles r where r.user_id = auth.uid() and r.is_active
$$;

create or replace function public.user_has_app_permission(p_user_id uuid, p_permission text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.user_roles r
    join public.role_permissions p on p.role = r.role
   where r.user_id = p_user_id and r.is_active and p.permission = p_permission)
$$;

-- Raises unless the signed-in user holds at least one of the permissions.
create or replace function public.require_app_permission(variadic p_permissions text[])
returns void language plpgsql stable security definer set search_path = '' as $$
declare v_role text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = 'insufficient_privilege';
  end if;
  select r.role into v_role from public.user_roles r where r.user_id = auth.uid() and r.is_active;
  if v_role is null then
    raise exception 'Access denied: no Noventra role is assigned to this account' using errcode = 'insufficient_privilege';
  end if;
  if not exists (select 1 from public.role_permissions p where p.role = v_role and p.permission = any(p_permissions)) then
    raise exception 'Access denied: your role does not permit this action' using errcode = 'insufficient_privilege';
  end if;
end $$;

-- Raises when a Business Unit user targets an action outside their unit.
create or replace function public.require_action_in_scope(p_action_id uuid)
returns void language plpgsql stable security definer set search_path = '' as $$
declare v_role text; v_bu uuid;
begin
  select r.role, r.business_unit_id into v_role, v_bu from public.user_roles r where r.user_id = auth.uid() and r.is_active;
  if v_role in ('bu_head','bu_maker') and not exists (
       select 1 from public.remediation_actions a where a.id = p_action_id and a.owner_business_unit_id = v_bu) then
    raise exception 'Access denied: this remediation action belongs to another Business Unit' using errcode = 'insufficient_privilege';
  end if;
end $$;

revoke all on function public.current_app_role() from public, anon, authenticated;
revoke all on function public.current_app_bu() from public, anon, authenticated;
revoke all on function public.user_has_app_permission(uuid, text) from public, anon, authenticated;
revoke all on function public.require_app_permission(text[]) from public, anon, authenticated;
revoke all on function public.require_action_in_scope(uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. What the signed-in user may see and do (drives the app)
-- ---------------------------------------------------------------------------
create or replace function public.get_my_access_v1()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r record; v_perms text[]; v_pages text[];
begin
  if auth.uid() is null then raise exception 'Authentication required' using errcode = 'insufficient_privilege'; end if;
  select ur.role, ur.business_unit_id, b.code bu_code, b.name bu_name
    into r
    from public.user_roles ur left join public.business_units b on b.id = ur.business_unit_id
   where ur.user_id = auth.uid() and ur.is_active;
  if r.role is null then
    return jsonb_build_object('role', null, 'role_label', 'No role assigned', 'pages', '[]'::jsonb,
      'permissions', '[]'::jsonb, 'default_page', null, 'business_unit', null);
  end if;
  select array_agg(permission order by permission) into v_perms from public.role_permissions where role = r.role;
  select array_agg(substr(p, 6) order by array_position(
           array['page:users','page:home','page:remediation','page:regulatory','page:gap','page:reminders','page:cet','page:builder','page:ai','page:reports','page:audit'], p))
    into v_pages from unnest(v_perms) p where p like 'page:%';
  return jsonb_build_object(
    'role', r.role,
    'role_label', case r.role
        when 'admin' then 'System Administrator'
        when 'head_compliance' then 'Head of Compliance'
        when 'compliance_manager' then 'Compliance Manager'
        when 'compliance_executive' then 'Compliance Executive'
        when 'bu_head' then 'Head of ' || r.bu_name
        when 'bu_maker' then r.bu_name || ' Maker' end,
    'business_unit', case when r.business_unit_id is null then null
        else jsonb_build_object('id', r.business_unit_id, 'code', r.bu_code, 'name', r.bu_name) end,
    'scope', case when r.role in ('bu_head','bu_maker') then 'business_unit' else 'all' end,
    'pages', to_jsonb(v_pages),
    'permissions', to_jsonb(v_perms),
    'default_page', v_pages[1]);
end $$;
revoke all on function public.get_my_access_v1() from public, anon;
grant execute on function public.get_my_access_v1() to authenticated;

-- ---------------------------------------------------------------------------
-- 5. Permission-checked wrappers for existing browser RPCs (logic unchanged)
-- ---------------------------------------------------------------------------
alter function public.get_phase3_7_workspace_v1() rename to get_phase3_7_workspace_core_v1;
alter function public.get_secure_upload_context_v1() rename to get_secure_upload_context_core_v1;
alter function public.register_secure_upload_v1(jsonb) rename to register_secure_upload_core_v1;
alter function public.get_phase8_builder_workspace_v1() rename to get_phase8_builder_workspace_core_v1;
alter function public.save_form_template_v1(jsonb) rename to save_form_template_core_v1;
alter function public.publish_form_template_v1(uuid) rename to publish_form_template_core_v1;
alter function public.save_workflow_template_v1(jsonb) rename to save_workflow_template_core_v1;
alter function public.publish_workflow_template_v1(uuid) rename to publish_workflow_template_core_v1;
alter function public.get_phase9_dashboard_v1(uuid, jsonb) rename to get_phase9_dashboard_core_v1;
alter function public.save_phase9_dashboard_layout_v1(jsonb) rename to save_phase9_dashboard_layout_core_v1;
alter function public.get_phase10_intelligence_history_v1(integer) rename to get_phase10_intelligence_history_core_v1;
alter function public.review_phase10_intelligence_response_v1(uuid, text, text) rename to review_phase10_intelligence_response_core_v1;
alter function public.get_phase10_intelligence_context_v1(jsonb) rename to get_phase10_intelligence_context_core_v1;

revoke all on function public.get_phase3_7_workspace_core_v1() from public, anon, authenticated;
revoke all on function public.get_secure_upload_context_core_v1() from public, anon, authenticated;
revoke all on function public.register_secure_upload_core_v1(jsonb) from public, anon, authenticated;
revoke all on function public.get_phase8_builder_workspace_core_v1() from public, anon, authenticated;
revoke all on function public.save_form_template_core_v1(jsonb) from public, anon, authenticated;
revoke all on function public.publish_form_template_core_v1(uuid) from public, anon, authenticated;
revoke all on function public.save_workflow_template_core_v1(jsonb) from public, anon, authenticated;
revoke all on function public.publish_workflow_template_core_v1(uuid) from public, anon, authenticated;
revoke all on function public.get_phase9_dashboard_core_v1(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.save_phase9_dashboard_layout_core_v1(jsonb) from public, anon, authenticated;
revoke all on function public.get_phase10_intelligence_history_core_v1(integer) from public, anon, authenticated;
revoke all on function public.review_phase10_intelligence_response_core_v1(uuid, text, text) from public, anon, authenticated;
revoke all on function public.get_phase10_intelligence_context_core_v1(jsonb) from public, anon, authenticated;

-- Phase 3–7 workspace: Business Unit users see only their unit; no gap or CET data.
create or replace function public.get_phase3_7_workspace_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_role text; v_bu uuid; v_data jsonb; v_actions uuid[];
begin
  perform public.require_app_permission('page:regulatory','page:gap','page:remediation','page:reminders','page:cet');
  v_role := public.current_app_role(); v_bu := public.current_app_bu();
  v_data := public.get_phase3_7_workspace_core_v1();
  if v_role in ('bu_head','bu_maker') then
    select coalesce(array_agg(id), '{}') into v_actions from public.remediation_actions where owner_business_unit_id = v_bu;
    v_data := jsonb_set(v_data, '{remediation,actions}', coalesce((
      select jsonb_agg(x) from jsonb_array_elements(v_data->'remediation'->'actions') x
       where (x->>'action_id')::uuid = any(v_actions)), '[]'::jsonb));
    v_data := jsonb_set(v_data, '{reminders,queue}', coalesce((
      select jsonb_agg(x) from jsonb_array_elements(v_data->'reminders'->'queue') x
       where (x->>'action_id')::uuid = any(v_actions)), '[]'::jsonb));
    v_data := jsonb_set(v_data, '{gap}', '{"assessments":[],"findings":[]}'::jsonb);
    v_data := jsonb_set(v_data, '{cet}', '{"assessments":[],"items":[]}'::jsonb);
  end if;
  return v_data || jsonb_build_object('access_scope',
    case when v_role in ('bu_head','bu_maker') then 'business_unit' else 'all' end);
end $$;

create or replace function public.get_secure_upload_context_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_role text; v_bu uuid; v_data jsonb;
begin
  perform public.require_app_permission('regulatory_upload','internal_upload','evidence_upload','page:remediation');
  v_role := public.current_app_role(); v_bu := public.current_app_bu();
  v_data := public.get_secure_upload_context_core_v1();
  if v_role in ('bu_head','bu_maker') then
    v_data := jsonb_build_object(
      'regulatory_documents', '[]'::jsonb,
      'remediation_actions', coalesce((
        select jsonb_agg(x) from jsonb_array_elements(v_data->'remediation_actions') x
         where exists (select 1 from public.remediation_actions a
                        where a.id = (x->>'id')::uuid and a.owner_business_unit_id = v_bu)), '[]'::jsonb));
  end if;
  return v_data;
end $$;

create or replace function public.register_secure_upload_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_module text := lower(coalesce(nullif(trim(p_payload->>'module_key'),''),''));
begin
  if v_module = 'regulatory' then perform public.require_app_permission('regulatory_upload');
  elsif v_module = 'internal' then perform public.require_app_permission('internal_upload');
  elsif v_module = 'evidence' then
    perform public.require_app_permission('evidence_upload');
    perform public.require_action_in_scope(nullif(p_payload->>'target_entity_id','')::uuid);
  else raise exception 'Invalid upload module';
  end if;
  return public.register_secure_upload_core_v1(p_payload);
end $$;

create or replace function public.get_phase8_builder_workspace_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_app_permission('page:builder');
  return public.get_phase8_builder_workspace_core_v1();
end $$;

create or replace function public.save_form_template_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('builder_edit');
  return public.save_form_template_core_v1(p_payload);
end $$;

create or replace function public.publish_form_template_v1(p_version_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('builder_publish');
  return public.publish_form_template_core_v1(p_version_id);
end $$;

create or replace function public.save_workflow_template_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('builder_edit');
  return public.save_workflow_template_core_v1(p_payload);
end $$;

create or replace function public.publish_workflow_template_v1(p_workflow_definition_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('builder_publish');
  return public.publish_workflow_template_core_v1(p_workflow_definition_id);
end $$;

create or replace function public.get_phase9_dashboard_v1(p_layout_id uuid default null, p_filters jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('page:home');
  return public.get_phase9_dashboard_core_v1(p_layout_id, p_filters);
end $$;

create or replace function public.save_phase9_dashboard_layout_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('page:home');
  return public.save_phase9_dashboard_layout_core_v1(p_payload);
end $$;

create or replace function public.get_phase10_intelligence_history_v1(p_limit integer default 20)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.require_app_permission('intelligence_ask');
  return public.get_phase10_intelligence_history_core_v1(p_limit);
end $$;

create or replace function public.review_phase10_intelligence_response_v1(p_query_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('intelligence_review');
  return public.review_phase10_intelligence_response_core_v1(p_query_id, p_decision, p_comment);
end $$;

-- Called by n8n (service role) with the requester taken from the verified JWT.
create or replace function public.get_phase10_intelligence_context_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.user_has_app_permission(nullif(p_payload->>'requester_user_id','')::uuid, 'intelligence_ask') then
    raise exception 'Access denied: the requester is not permitted to use Noventra Intelligence'
      using errcode = 'insufficient_privilege';
  end if;
  return public.get_phase10_intelligence_context_core_v1(p_payload);
end $$;

grant execute on function public.get_phase3_7_workspace_v1() to authenticated;
grant execute on function public.get_secure_upload_context_v1() to authenticated;
grant execute on function public.register_secure_upload_v1(jsonb) to authenticated;
grant execute on function public.get_phase8_builder_workspace_v1() to authenticated;
grant execute on function public.save_form_template_v1(jsonb) to authenticated;
grant execute on function public.publish_form_template_v1(uuid) to authenticated;
grant execute on function public.save_workflow_template_v1(jsonb) to authenticated;
grant execute on function public.publish_workflow_template_v1(uuid) to authenticated;
grant execute on function public.get_phase9_dashboard_v1(uuid, jsonb) to authenticated;
grant execute on function public.save_phase9_dashboard_layout_v1(jsonb) to authenticated;
grant execute on function public.get_phase10_intelligence_history_v1(integer) to authenticated;
grant execute on function public.review_phase10_intelligence_response_v1(uuid, text, text) to authenticated;
revoke all on function public.get_phase10_intelligence_context_v1(jsonb) from public, anon, authenticated;
grant execute on function public.get_phase10_intelligence_context_v1(jsonb) to service_role;

-- ---------------------------------------------------------------------------
-- 6. Phase 3–7 action wrappers (from 017) with permission and unit checks
-- ---------------------------------------------------------------------------
create or replace function public.review_regulatory_clause_live_v1(
  p_clause_id uuid, p_review_status text, p_applicability_status text, p_rationale text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_user_id uuid := auth.uid();
  v_before public.regulatory_clauses%rowtype;
  v_after public.regulatory_clauses%rowtype;
begin
  perform public.require_app_permission('clause_review');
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
  perform public.require_app_permission('gap_review');
  return public.review_gap_assessment_finding_v1(p_finding_id, p_outcome, p_comment);
end;
$$;

create or replace function public.review_remediation_evidence_live_v1(p_evidence_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('evidence_review');
  return public.review_remediation_evidence_v1(p_evidence_id, p_decision, p_comment, auth.uid());
end;
$$;

create or replace function public.request_remediation_extension_live_v1(p_action_id uuid, p_requested_due_date date, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('extension_request');
  perform public.require_action_in_scope(p_action_id);
  return public.request_remediation_extension_v1(p_action_id, p_requested_due_date, p_reason, auth.uid());
end;
$$;

create or replace function public.review_remediation_extension_live_v1(p_extension_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('extension_review');
  return public.review_remediation_extension_v1(p_extension_id, p_decision, p_comment, auth.uid());
end;
$$;

create or replace function public.verify_remediation_closure_live_v1(p_action_id uuid, p_comment text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('closure_verify');
  return public.verify_remediation_closure_v1(p_action_id, p_comment, auth.uid());
end;
$$;

create or replace function public.record_cet_test_result_live_v1(p_payload jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('cet_test');
  return public.record_cet_test_result_v1(coalesce(p_payload,'{}'::jsonb) || jsonb_build_object('tested_by',auth.uid()));
end;
$$;

create or replace function public.review_cet_item_live_v1(p_cet_item_id uuid, p_decision text, p_comment text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('cet_review');
  return public.review_cet_item_v1(p_cet_item_id, p_decision, p_comment, auth.uid());
end;
$$;

create or replace function public.complete_cet_assessment_live_v1(p_assessment_id uuid, p_comment text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.require_app_permission('cet_complete');
  return public.complete_cet_assessment_v1(p_assessment_id, auth.uid(), p_comment);
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. User administration (audited)
-- ---------------------------------------------------------------------------
create or replace function public.admin_list_users_v1()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_app_permission('admin_users');
  return jsonb_build_object(
    'users', coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', u.id, 'email', u.email, 'last_sign_in_at', u.last_sign_in_at,
        'role', r.role, 'is_active', coalesce(r.is_active, false),
        'business_unit_code', b.code, 'business_unit_name', b.name) order by u.email)
      from auth.users u
      left join public.user_roles r on r.user_id = u.id
      left join public.business_units b on b.id = r.business_unit_id), '[]'::jsonb),
    'business_units', coalesce((
      select jsonb_agg(jsonb_build_object('code', b.code, 'name', b.name) order by b.name)
      from public.business_units b where b.is_active), '[]'::jsonb),
    'roles', '["admin","head_compliance","compliance_manager","compliance_executive","bu_head","bu_maker"]'::jsonb);
end $$;

create or replace function public.admin_set_user_role_v1(p_user_id uuid, p_role text, p_business_unit_code text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_before public.user_roles%rowtype; v_after public.user_roles%rowtype; v_bu uuid;
begin
  perform public.require_app_permission('admin_users');
  if p_user_id = auth.uid() then raise exception 'You cannot change your own role'; end if;
  if not exists (select 1 from auth.users where id = p_user_id) then raise exception 'User not found'; end if;
  select * into v_before from public.user_roles where user_id = p_user_id;
  p_role := nullif(lower(btrim(p_role)), '');

  if p_role is null or p_role = 'none' then
    update public.user_roles set is_active = false, assigned_by = auth.uid(), assigned_at = now()
     where user_id = p_user_id returning * into v_after;
  else
    if p_role in ('bu_head','bu_maker') then
      select id into v_bu from public.business_units where code = upper(btrim(p_business_unit_code)) and is_active;
      if v_bu is null then raise exception 'A valid Business Unit is required for this role'; end if;
    end if;
    insert into public.user_roles (user_id, role, business_unit_id, is_active, assigned_by, assigned_at)
    values (p_user_id, p_role, v_bu, true, auth.uid(), now())
    on conflict (user_id) do update
      set role = excluded.role, business_unit_id = excluded.business_unit_id, is_active = true,
          assigned_by = excluded.assigned_by, assigned_at = excluded.assigned_at
    returning * into v_after;
  end if;

  insert into public.audit_events (actor_user_id, actor_type, action, entity_type, entity_id, module_key, before_state, after_state)
  values (auth.uid(), 'admin', 'user_role_assigned', 'user', p_user_id::text, 'administration',
          to_jsonb(v_before), to_jsonb(v_after));
  return jsonb_build_object('ok', true, 'user_id', p_user_id, 'role', v_after.role, 'is_active', v_after.is_active);
end $$;

revoke all on function public.admin_list_users_v1() from public, anon;
revoke all on function public.admin_set_user_role_v1(uuid, text, text) from public, anon;
grant execute on function public.admin_list_users_v1() to authenticated;
grant execute on function public.admin_set_user_role_v1(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 8. Initial test-user assignments (owner request, 1 Dec 2026), audited
-- ---------------------------------------------------------------------------
with seed(email, role, bu_code) as (values
  ('abc+nov-admin@gmail.com',    'admin',                null),
  ('abc+nov-hoc@gmail.com',      'head_compliance',      null),
  ('abc+nov-mgr@gmail.com',      'compliance_manager',   null),
  ('abc+nov-exec@gmail.com',     'compliance_executive', null),
  ('abc+nov-exec2@gmail.com',    'compliance_executive', null),
  ('abc+nov-hops@gmail.com',     'bu_head',              'OPS'),
  ('abc+nov-opsmaker@gmail.com', 'bu_maker',             'OPS'),
  ('abc+nov-hcc@gmail.com',      'bu_head',              'CC'),
  ('abc+nov-ccmaker@gmail.com',  'bu_maker',             'CC')
), ins as (
  insert into public.user_roles (user_id, role, business_unit_id, is_active, assigned_at)
  select u.id, s.role, b.id, true, now()
    from seed s
    join auth.users u on lower(u.email) = lower(s.email)
    left join public.business_units b on b.code = s.bu_code
  on conflict (user_id) do update
    set role = excluded.role, business_unit_id = excluded.business_unit_id, is_active = true, assigned_at = now()
  returning *
)
insert into public.audit_events (actor_type, action, entity_type, entity_id, module_key, after_state, metadata)
select 'system', 'user_role_assigned', 'user', ins.user_id::text, 'administration', to_jsonb(ins),
       jsonb_build_object('source', 'migration 019 test-user setup')
  from ins;

notify pgrst, 'reload schema';
