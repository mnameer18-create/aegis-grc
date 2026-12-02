-- 023 — C3: central log of n8n workflow failures (assurance, 1 Dec 2026).
-- The n8n error workflow "Noventra | Error Alerts v1" posts every failed Noventra execution here
-- (service role only). Admin and Head of Compliance can list and acknowledge failures.
-- External notification (email/Teams) can be added later in the same n8n workflow once a
-- delivery credential exists; this log is the system of record either way.

create table if not exists public.workflow_error_events (
  id bigint generated always as identity primary key,
  occurred_at timestamptz not null default now(),
  workflow_id text,
  workflow_name text,
  execution_id text,
  execution_url text,
  execution_mode text,
  failed_node text,
  error_message text,
  retry_of text,
  payload jsonb not null default '{}'::jsonb,
  acknowledged_by uuid references auth.users(id),
  acknowledged_at timestamptz,
  acknowledgement_comment text
);

create index if not exists workflow_error_events_open_idx
  on public.workflow_error_events (occurred_at desc) where acknowledged_at is null;

alter table public.workflow_error_events enable row level security;
revoke all on table public.workflow_error_events from public, anon, authenticated;

insert into public.role_permissions(role, permission)
values ('admin','system_alerts'), ('head_compliance','system_alerts')
on conflict do nothing;

-- Called by n8n (service role) from the Error Trigger payload.
create or replace function public.log_workflow_error_v1(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id bigint;
begin
  insert into public.workflow_error_events(
    workflow_id, workflow_name, execution_id, execution_url, execution_mode,
    failed_node, error_message, retry_of, payload
  )
  values(
    left(p_payload #>> '{workflow,id}', 100),
    left(p_payload #>> '{workflow,name}', 300),
    left(p_payload #>> '{execution,id}', 100),
    left(p_payload #>> '{execution,url}', 1000),
    left(p_payload #>> '{execution,mode}', 50),
    left(p_payload #>> '{execution,lastNodeExecuted}', 300),
    left(coalesce(p_payload #>> '{execution,error,message}', p_payload #>> '{trigger,error,message}', 'Unknown error'), 2000),
    left(p_payload #>> '{execution,retryOf}', 100),
    jsonb_build_object(
      'error_name', left(coalesce(p_payload #>> '{execution,error,name}', p_payload #>> '{trigger,error,name}'), 200),
      'error_description', left(coalesce(p_payload #>> '{execution,error,description}', ''), 2000)
    )
  )
  returning id into v_id;

  return jsonb_build_object('ok', true, 'error_event_id', v_id);
end
$$;

-- Browser: open (and recent acknowledged) failures for Admin / Head of Compliance.
create or replace function public.get_workflow_errors_v1(p_include_acknowledged boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_app_permission('system_alerts');
  return jsonb_build_object(
    'open_count', (select count(*) from public.workflow_error_events where acknowledged_at is null),
    'errors', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.occurred_at desc) from (
        select id, occurred_at, workflow_name, execution_id, execution_url, execution_mode,
               failed_node, error_message, acknowledged_by, acknowledged_at, acknowledgement_comment
        from public.workflow_error_events
        where p_include_acknowledged or acknowledged_at is null
        order by occurred_at desc
        limit 100
      ) x
    ), '[]'::jsonb)
  );
end
$$;

create or replace function public.acknowledge_workflow_error_v1(p_error_event_id bigint, p_comment text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_row public.workflow_error_events%rowtype;
begin
  perform public.require_app_permission('system_alerts');
  if nullif(btrim(p_comment), '') is null then
    raise exception 'A comment is required to acknowledge a workflow failure';
  end if;

  update public.workflow_error_events
     set acknowledged_by = v_user, acknowledged_at = now(), acknowledgement_comment = btrim(p_comment)
   where id = p_error_event_id and acknowledged_at is null
  returning * into v_row;
  if not found then raise exception 'Workflow failure not found or already acknowledged'; end if;

  insert into public.audit_events(actor_user_id, actor_type, action, entity_type, entity_id, module_key, after_state)
  values (v_user, 'user', 'workflow_error_acknowledged', 'workflow_error_event', v_row.id::text, 'platform', to_jsonb(v_row));

  return jsonb_build_object('ok', true, 'error_event_id', v_row.id);
end
$$;

revoke all on function public.log_workflow_error_v1(jsonb) from public, anon, authenticated;
grant execute on function public.log_workflow_error_v1(jsonb) to service_role;
revoke all on function public.get_workflow_errors_v1(boolean) from public, anon;
revoke all on function public.acknowledge_workflow_error_v1(bigint, text) from public, anon;
grant execute on function public.get_workflow_errors_v1(boolean) to authenticated;
grant execute on function public.acknowledge_workflow_error_v1(bigint, text) to authenticated;
