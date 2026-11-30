-- Noventra Phase 8 — Configurable Workflow & Form Builder
-- Additive migration for versioned templates, approval routing and conditional rules.

begin;

create table if not exists public.form_templates (
  id uuid primary key default gen_random_uuid(),
  template_key text not null unique,
  name text not null,
  module_key text not null,
  description text,
  current_version integer not null default 0,
  status text not null default 'draft',
  created_by uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status in ('draft','published','archived'))
);

create table if not exists public.form_template_versions (
  id uuid primary key default gen_random_uuid(),
  form_template_id uuid not null references public.form_templates(id) on delete cascade,
  version integer not null,
  status text not null default 'draft',
  fields jsonb not null default '[]'::jsonb,
  layout jsonb not null default '{}'::jsonb,
  change_note text,
  created_by uuid not null,
  created_at timestamptz not null default now(),
  published_at timestamptz,
  published_by uuid,
  unique(form_template_id,version),
  check (status in ('draft','published','archived')),
  check (jsonb_typeof(fields)='array')
);

alter table public.workflow_definitions
  add column if not exists template_key text,
  add column if not exists status text not null default 'draft',
  add column if not exists form_template_version_id uuid references public.form_template_versions(id),
  add column if not exists routing_rules jsonb not null default '[]'::jsonb,
  add column if not exists published_at timestamptz,
  add column if not exists published_by uuid;

create unique index if not exists workflow_definitions_template_version_uq
  on public.workflow_definitions(template_key,version)
  where template_key is not null;

create index if not exists form_template_versions_lookup_idx
  on public.form_template_versions(form_template_id,version desc);

create index if not exists workflow_definitions_builder_idx
  on public.workflow_definitions(template_key,version desc,status);

alter table public.form_templates enable row level security;
alter table public.form_template_versions enable row level security;

revoke all on public.form_templates from anon,authenticated;
revoke all on public.form_template_versions from anon,authenticated;
grant all on public.form_templates to service_role;
grant all on public.form_template_versions to service_role;

create or replace function public.get_phase8_builder_workspace_v1()
returns jsonb language sql security definer
set search_path=public
as $$
  select jsonb_build_object(
    'workflow_templates',coalesce((
      select jsonb_agg(to_jsonb(x) order by x.updated_at desc)
      from (
        select distinct on (coalesce(template_key,id::text))
          id,coalesce(template_key,id::text) as template_key,name,module_key,
          description,version,status,routing_rules,definition,form_template_version_id,
          created_at,updated_at,published_at
        from public.workflow_definitions
        order by coalesce(template_key,id::text),version desc
      ) x
    ),'[]'::jsonb),
    'form_templates',coalesce((
      select jsonb_agg(jsonb_build_object(
        'id',f.id,'template_key',f.template_key,'name',f.name,'module_key',f.module_key,
        'description',f.description,'current_version',f.current_version,'status',f.status,
        'updated_at',f.updated_at,'version_id',v.id,'fields',coalesce(v.fields,'[]'::jsonb),
        'layout',coalesce(v.layout,'{}'::jsonb)
      ) order by f.updated_at desc)
      from public.form_templates f
      left join public.form_template_versions v
        on v.form_template_id=f.id and v.version=f.current_version
    ),'[]'::jsonb),
    'business_units',coalesce((
      select jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name) order by name)
      from public.business_units where is_active=true
    ),'[]'::jsonb)
  );
$$;

create or replace function public.save_form_template_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_user uuid:=auth.uid();
  v_key text:=lower(regexp_replace(coalesce(nullif(trim(p_payload->>'template_key'),''),nullif(trim(p_payload->>'name'),'')),'[^a-zA-Z0-9]+','-','g'));
  v_name text:=nullif(trim(p_payload->>'name'),'');
  v_module text:=coalesce(nullif(trim(p_payload->>'module_key'),''),'compliance');
  v_fields jsonb:=coalesce(p_payload->'fields','[]'::jsonb);
  v_form public.form_templates%rowtype;
  v_version public.form_template_versions%rowtype;
  v_next integer;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  if v_name is null then raise exception 'Form name is required'; end if;
  if jsonb_typeof(v_fields)<>'array' or jsonb_array_length(v_fields)=0 then raise exception 'Add at least one form field'; end if;
  if exists(
    select 1 from jsonb_array_elements(v_fields) f
    where coalesce(f->>'type','') not in ('text','textarea','number','date','select','checkbox','file','user','business_unit')
       or nullif(trim(f->>'label'),'') is null
  ) then raise exception 'Every field needs a valid label and type'; end if;

  select * into v_form from public.form_templates where template_key=v_key for update;
  if not found then
    insert into public.form_templates(template_key,name,module_key,description,created_by)
    values(v_key,v_name,v_module,nullif(trim(p_payload->>'description'),''),v_user)
    returning * into v_form;
  else
    update public.form_templates
      set name=v_name,module_key=v_module,description=nullif(trim(p_payload->>'description'),''),
          updated_at=now()
      where id=v_form.id returning * into v_form;
  end if;

  v_next:=v_form.current_version+1;
  insert into public.form_template_versions(
    form_template_id,version,status,fields,layout,change_note,created_by
  ) values(
    v_form.id,v_next,'draft',v_fields,coalesce(p_payload->'layout','{}'::jsonb),
    nullif(trim(p_payload->>'change_note'),''),v_user
  ) returning * into v_version;

  update public.form_templates set current_version=v_next,status='draft',updated_at=now()
    where id=v_form.id returning * into v_form;

  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_user,'user','form_template_version_saved','form_template',v_form.id::text,'workflow_builder',
    jsonb_build_object('template',to_jsonb(v_form),'version',to_jsonb(v_version)),
    jsonb_build_object('template_key',v_key,'version',v_next));

  return jsonb_build_object('ok',true,'template_id',v_form.id,'version_id',v_version.id,
    'template_key',v_key,'version',v_next,'status','draft');
end $$;

create or replace function public.publish_form_template_v1(p_version_id uuid)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare v_user uuid:=auth.uid(); v_version public.form_template_versions%rowtype;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  select * into v_version from public.form_template_versions where id=p_version_id for update;
  if not found then raise exception 'Form template version not found'; end if;

  update public.form_template_versions set status='archived'
    where form_template_id=v_version.form_template_id and status='published' and id<>p_version_id;
  update public.form_template_versions
    set status='published',published_at=now(),published_by=v_user where id=p_version_id returning * into v_version;
  update public.form_templates
    set current_version=v_version.version,status='published',updated_at=now() where id=v_version.form_template_id;

  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state)
  values(v_user,'user','form_template_published','form_template_version',v_version.id::text,
    'workflow_builder',to_jsonb(v_version));

  return jsonb_build_object('ok',true,'version_id',v_version.id,'version',v_version.version,'status','published');
end $$;

create or replace function public.save_workflow_template_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_user uuid:=auth.uid();
  v_name text:=nullif(trim(p_payload->>'name'),'');
  v_key text:=lower(regexp_replace(coalesce(nullif(trim(p_payload->>'template_key'),''),v_name),'[^a-zA-Z0-9]+','-','g'));
  v_module text:=coalesce(nullif(trim(p_payload->>'module_key'),''),'compliance');
  v_steps jsonb:=coalesce(p_payload->'steps','[]'::jsonb);
  v_rules jsonb:=coalesce(p_payload->'routing_rules','[]'::jsonb);
  v_version integer;
  v_definition public.workflow_definitions%rowtype;
  v_step jsonb;
  v_order integer:=0;
  v_form_version uuid:=nullif(p_payload->>'form_template_version_id','')::uuid;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  if v_name is null then raise exception 'Workflow name is required'; end if;
  if jsonb_typeof(v_steps)<>'array' or jsonb_array_length(v_steps)=0 then raise exception 'Add at least one approval step'; end if;
  if jsonb_typeof(v_rules)<>'array' then raise exception 'Routing rules must be an array'; end if;
  if exists(
    select 1 from jsonb_array_elements(v_steps) s
    where nullif(trim(s->>'name'),'') is null
       or coalesce(s->>'approver_type','role') not in ('role','user','business_unit','dynamic')
  ) then raise exception 'Every workflow step needs a valid name and approver type'; end if;

  select coalesce(max(version),0)+1 into v_version
    from public.workflow_definitions where template_key=v_key;

  insert into public.workflow_definitions(
    name,module_key,description,version,is_active,definition,created_by,
    template_key,status,form_template_version_id,routing_rules
  ) values(
    v_name,v_module,nullif(trim(p_payload->>'description'),''),v_version,false,
    jsonb_build_object('steps',v_steps,'routing_rules',v_rules),v_user,
    v_key,'draft',v_form_version,v_rules
  ) returning * into v_definition;

  for v_step in select value from jsonb_array_elements(v_steps)
  loop
    v_order:=v_order+1;
    insert into public.workflow_approval_steps(
      workflow_definition_id,step_key,step_name,step_order,approver_type,
      approver_role,approver_user_id,approver_business_unit_id,
      minimum_approvals,conditions,can_return,can_reject,can_delegate
    ) values(
      v_definition.id,
      coalesce(nullif(v_step->>'key',''),'step-'||v_order),
      v_step->>'name',v_order,coalesce(v_step->>'approver_type','role'),
      nullif(v_step->>'approver_role',''),
      nullif(v_step->>'approver_user_id','')::uuid,
      nullif(v_step->>'approver_business_unit_id','')::uuid,
      greatest(coalesce((v_step->>'minimum_approvals')::integer,1),1),
      coalesce(v_step->'conditions','{}'::jsonb),
      coalesce((v_step->>'can_return')::boolean,true),
      coalesce((v_step->>'can_reject')::boolean,true),
      coalesce((v_step->>'can_delegate')::boolean,false)
    );
  end loop;

  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_user,'user','workflow_template_version_saved','workflow_definition',v_definition.id::text,
    'workflow_builder',to_jsonb(v_definition),
    jsonb_build_object('template_key',v_key,'version',v_version,'steps',jsonb_array_length(v_steps)));

  return jsonb_build_object('ok',true,'workflow_definition_id',v_definition.id,
    'template_key',v_key,'version',v_version,'status','draft');
end $$;

create or replace function public.publish_workflow_template_v1(p_workflow_definition_id uuid)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare v_user uuid:=auth.uid(); v_workflow public.workflow_definitions%rowtype;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  select * into v_workflow from public.workflow_definitions where id=p_workflow_definition_id for update;
  if not found then raise exception 'Workflow template not found'; end if;
  if v_workflow.template_key is null then raise exception 'Only builder templates can be published here'; end if;

  update public.workflow_definitions set status='archived',is_active=false
    where template_key=v_workflow.template_key and status='published' and id<>p_workflow_definition_id;
  update public.workflow_definitions
    set status='published',is_active=true,published_at=now(),published_by=v_user,updated_at=now()
    where id=p_workflow_definition_id returning * into v_workflow;

  insert into public.audit_events(actor_user_id,actor_type,action,entity_type,entity_id,module_key,after_state)
  values(v_user,'user','workflow_template_published','workflow_definition',v_workflow.id::text,
    'workflow_builder',to_jsonb(v_workflow));

  return jsonb_build_object('ok',true,'workflow_definition_id',v_workflow.id,
    'template_key',v_workflow.template_key,'version',v_workflow.version,'status','published');
end $$;

revoke all on function public.get_phase8_builder_workspace_v1() from public;
grant execute on function public.get_phase8_builder_workspace_v1() to authenticated;
revoke all on function public.save_form_template_v1(jsonb) from public;
grant execute on function public.save_form_template_v1(jsonb) to authenticated;
revoke all on function public.publish_form_template_v1(uuid) from public;
grant execute on function public.publish_form_template_v1(uuid) to authenticated;
revoke all on function public.save_workflow_template_v1(jsonb) from public;
grant execute on function public.save_workflow_template_v1(jsonb) to authenticated;
revoke all on function public.publish_workflow_template_v1(uuid) from public;
grant execute on function public.publish_workflow_template_v1(uuid) to authenticated;

comment on table public.form_templates is 'Reusable Noventra form templates with immutable version history.';
comment on table public.form_template_versions is 'Versioned field schemas and layouts produced by the Phase 8 form builder.';

notify pgrst,'reload schema';
commit;
