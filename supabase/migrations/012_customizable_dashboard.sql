-- Noventra Phase 9 — Customizable Dashboard
-- Additive migration for a user-owned widget catalogue, saved layouts and live metrics.

begin;

create table if not exists public.dashboard_widget_catalog (
  widget_key text primary key,
  name text not null,
  description text not null,
  module_key text not null,
  default_size text not null default 'compact',
  allowed_sizes jsonb not null default '["compact","wide"]'::jsonb,
  display_order integer not null default 0,
  is_active boolean not null default true,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (default_size in ('compact','wide','full')),
  check (jsonb_typeof(allowed_sizes)='array')
);

insert into public.dashboard_widget_catalog
  (widget_key,name,description,module_key,default_size,allowed_sizes,display_order)
values
  ('regulatory_requirements','Regulatory requirements','Requirements, applicability and review coverage.','regulatory','compact','["compact","wide"]',10),
  ('gap_findings','Gap findings','Compliant, partial and non-compliant findings.','gap_assessment','compact','["compact","wide"]',20),
  ('remediation_actions','Remediation actions','Open, validated and closed remediation actions.','remediation','compact','["compact","wide"]',30),
  ('pending_decisions','Pending decisions','Human reviews and approvals awaiting action.','compliance','compact','["compact","wide"]',40),
  ('overdue_actions','Overdue actions','Open actions beyond their effective due date.','remediation','compact','["compact","wide"]',50),
  ('evidence_review','Evidence review','Submitted evidence awaiting Compliance review.','remediation','compact','["compact","wide"]',60),
  ('cet_effectiveness','CET effectiveness','Reviewed control coverage and ineffective controls.','compliance_cet','wide','["compact","wide","full"]',70),
  ('compliance_trend','Compliance trend','Six-month movement across findings and actions.','compliance','wide','["wide","full"]',80)
on conflict(widget_key) do update set
  name=excluded.name,description=excluded.description,module_key=excluded.module_key,
  default_size=excluded.default_size,allowed_sizes=excluded.allowed_sizes,
  display_order=excluded.display_order,is_active=true,updated_at=now();

alter table public.dashboard_preferences
  add column if not exists name text not null default 'My dashboard',
  add column if not exists is_default boolean not null default false,
  add column if not exists version integer not null default 1,
  add column if not exists last_saved_at timestamptz;

alter table public.dashboard_preferences
  drop constraint if exists dashboard_preferences_user_id_dashboard_key_key;

create unique index if not exists dashboard_preferences_name_uq
  on public.dashboard_preferences(user_id,dashboard_key,lower(name));
create unique index if not exists dashboard_preferences_default_uq
  on public.dashboard_preferences(user_id,dashboard_key)
  where is_default=true;
create index if not exists dashboard_preferences_user_idx
  on public.dashboard_preferences(user_id,dashboard_key,updated_at desc);

alter table public.dashboard_widget_catalog enable row level security;
alter table public.dashboard_preferences enable row level security;

revoke all on public.dashboard_widget_catalog from anon,authenticated;
revoke all on public.dashboard_preferences from anon,authenticated;
grant all on public.dashboard_widget_catalog to service_role;
grant all on public.dashboard_preferences to service_role;

create or replace function public.get_phase9_dashboard_v1(
  p_layout_id uuid default null,
  p_filters jsonb default null
)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_user uuid:=auth.uid();
  v_layout public.dashboard_preferences%rowtype;
  v_filters jsonb;
  v_bu text;
  v_days integer;
  v_since timestamptz;
  v_items jsonb;
  v_metrics jsonb;
  v_trend jsonb;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;

  if p_layout_id is not null then
    select * into v_layout from public.dashboard_preferences
      where id=p_layout_id and user_id=v_user and dashboard_key='compliance_home';
  else
    select * into v_layout from public.dashboard_preferences
      where user_id=v_user and dashboard_key='compliance_home'
      order by is_default desc,updated_at desc limit 1;
  end if;

  if not found then
    v_items:='[
      {"widget_key":"regulatory_requirements","size":"compact"},
      {"widget_key":"gap_findings","size":"compact"},
      {"widget_key":"remediation_actions","size":"compact"},
      {"widget_key":"cet_effectiveness","size":"compact"},
      {"widget_key":"pending_decisions","size":"wide"},
      {"widget_key":"overdue_actions","size":"compact"},
      {"widget_key":"evidence_review","size":"compact"},
      {"widget_key":"compliance_trend","size":"wide"}
    ]'::jsonb;
    v_filters:=coalesce(p_filters,'{"period_days":365}'::jsonb);
  else
    v_items:=coalesce(v_layout.layout,'[]'::jsonb);
    v_filters:=coalesce(p_filters,v_layout.filters,'{"period_days":365}'::jsonb);
  end if;

  v_bu:=nullif(trim(v_filters->>'business_unit'),'');
  v_days:=case when coalesce(v_filters->>'period_days','365') ~ '^\d+$'
    then greatest(least((v_filters->>'period_days')::integer,3650),1) else 365 end;
  v_since:=now()-make_interval(days=>v_days);

  select jsonb_build_object(
    'regulatory_total',(select count(*) from public.regulatory_clauses c where c.created_at>=v_since),
    'regulatory_pending',(select count(*) from public.regulatory_clauses c where c.created_at>=v_since and c.review_status in ('ai_extracted','pending_review')),
    'gap_total',(select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=v_since and (v_bu is null or a.business_unit=v_bu)),
    'gap_compliant',(select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=v_since and f.outcome='compliant' and (v_bu is null or a.business_unit=v_bu)),
    'gap_partial',(select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=v_since and f.outcome='partially_compliant' and (v_bu is null or a.business_unit=v_bu)),
    'gap_non_compliant',(select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=v_since and f.outcome='non_compliant' and (v_bu is null or a.business_unit=v_bu)),
    'gap_pending',(select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=v_since and f.status in ('draft','pending_review') and (v_bu is null or a.business_unit=v_bu)),
    'actions_open',(select count(*) from public.remediation_actions r where r.created_at>=v_since and r.status<>'closed' and (v_bu is null or r.owner_business_unit=v_bu)),
    'actions_closed',(select count(*) from public.remediation_actions r where r.created_at>=v_since and r.status='closed' and (v_bu is null or r.owner_business_unit=v_bu)),
    'actions_overdue',(select count(*) from public.remediation_actions r where r.status<>'closed' and coalesce(r.revised_due_date,r.due_date)<current_date and (v_bu is null or r.owner_business_unit=v_bu)),
    'evidence_pending',(select count(*) from public.evidence_items e join public.remediation_actions r on r.id=e.action_id where e.created_at>=v_since and e.review_status='pending_review' and (v_bu is null or r.owner_business_unit=v_bu)),
    'pending_decisions',(
      (select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=v_since and f.status in ('draft','pending_review') and (v_bu is null or a.business_unit=v_bu))+
      (select count(*) from public.evidence_items e join public.remediation_actions r on r.id=e.action_id where e.created_at>=v_since and e.review_status='pending_review' and (v_bu is null or r.owner_business_unit=v_bu))+
      (select count(*) from public.cet_items i join public.cet_assessments a on a.id=i.cet_assessment_id where i.updated_at>=v_since and i.review_status='pending_review' and (v_bu is null or a.business_unit=v_bu))
    ),
    'cet_total',(select count(*) from public.cet_items i join public.cet_assessments a on a.id=i.cet_assessment_id where i.created_at>=v_since and (v_bu is null or a.business_unit=v_bu)),
    'cet_reviewed',(select count(*) from public.cet_items i join public.cet_assessments a on a.id=i.cet_assessment_id where i.created_at>=v_since and i.review_status='confirmed' and (v_bu is null or a.business_unit=v_bu)),
    'cet_ineffective',(select count(*) from public.cet_items i join public.cet_assessments a on a.id=i.cet_assessment_id where i.created_at>=v_since and i.effectiveness_rating='ineffective' and (v_bu is null or a.business_unit=v_bu)),
    'cet_score',coalesce((select round(avg(a.score),1) from public.cet_assessments a where a.created_at>=v_since and a.status='approved' and (v_bu is null or a.business_unit=v_bu)),0)
  ) into v_metrics;

  select coalesce(jsonb_agg(jsonb_build_object(
    'month',to_char(m.month_start,'Mon'),
    'findings',(select count(*) from public.gap_assessment_findings f join public.gap_assessments a on a.id=f.assessment_id where f.created_at>=m.month_start and f.created_at<m.month_start+interval '1 month' and (v_bu is null or a.business_unit=v_bu)),
    'actions',(select count(*) from public.remediation_actions r where r.created_at>=m.month_start and r.created_at<m.month_start+interval '1 month' and (v_bu is null or r.owner_business_unit=v_bu)),
    'closed',(select count(*) from public.remediation_actions r where r.closed_at>=m.month_start and r.closed_at<m.month_start+interval '1 month' and (v_bu is null or r.owner_business_unit=v_bu))
  ) order by m.month_start),'[]'::jsonb) into v_trend
  from generate_series(date_trunc('month',current_date)-interval '5 months',date_trunc('month',current_date),interval '1 month') m(month_start);

  return jsonb_build_object(
    'catalog',(select coalesce(jsonb_agg(to_jsonb(c) order by c.display_order),'[]'::jsonb) from public.dashboard_widget_catalog c where c.is_active),
    'layouts',(select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'name',d.name,'is_default',d.is_default,'version',d.version,'updated_at',d.updated_at) order by d.is_default desc,d.updated_at desc),'[]'::jsonb) from public.dashboard_preferences d where d.user_id=v_user and d.dashboard_key='compliance_home'),
    'active_layout',case when v_layout.id is null then null else jsonb_build_object('id',v_layout.id,'name',v_layout.name,'is_default',v_layout.is_default,'version',v_layout.version) end,
    'items',v_items,'filters',v_filters,'metrics',v_metrics,'trend',v_trend,'generated_at',now()
  );
end $$;

create or replace function public.save_phase9_dashboard_layout_v1(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path=public
as $$
declare
  v_user uuid:=auth.uid();
  v_id uuid:=nullif(p_payload->>'layout_id','')::uuid;
  v_name text:=coalesce(nullif(trim(p_payload->>'name'),''),'My dashboard');
  v_items jsonb:=coalesce(p_payload->'items','[]'::jsonb);
  v_filters jsonb:=coalesce(p_payload->'filters','{}'::jsonb);
  v_default boolean:=coalesce((p_payload->>'is_default')::boolean,false);
  v_saved public.dashboard_preferences%rowtype;
begin
  if v_user is null then raise exception 'Authenticated user required'; end if;
  if jsonb_typeof(v_items)<>'array' or jsonb_array_length(v_items)=0 then raise exception 'Add at least one dashboard widget'; end if;
  if jsonb_array_length(v_items)>12 then raise exception 'A dashboard supports up to 12 widgets'; end if;
  if exists(select 1 from jsonb_array_elements(v_items) i where
    not exists(select 1 from public.dashboard_widget_catalog c where c.widget_key=i->>'widget_key' and c.is_active)
    or coalesce(i->>'size','compact') not in ('compact','wide','full')) then
    raise exception 'Dashboard contains an invalid widget or size';
  end if;
  if (select count(*) from jsonb_array_elements(v_items))<>(select count(distinct i->>'widget_key') from jsonb_array_elements(v_items) i) then
    raise exception 'A widget can appear only once';
  end if;

  if v_default then update public.dashboard_preferences set is_default=false where user_id=v_user and dashboard_key='compliance_home'; end if;

  if v_id is null then
    select * into v_saved from public.dashboard_preferences
      where user_id=v_user and dashboard_key='compliance_home' and lower(name)=lower(v_name) for update;
    if found then
      update public.dashboard_preferences set layout=v_items,filters=v_filters,
        visible_widgets=(select jsonb_agg(i->>'widget_key') from jsonb_array_elements(v_items) i),
        is_default=v_default,version=version+1,last_saved_at=now(),updated_at=now()
      where id=v_saved.id returning * into v_saved;
    else
      insert into public.dashboard_preferences(user_id,dashboard_key,name,layout,filters,visible_widgets,is_default,version,last_saved_at)
      values(v_user,'compliance_home',v_name,v_items,v_filters,(select jsonb_agg(i->>'widget_key') from jsonb_array_elements(v_items) i),v_default,1,now())
      returning * into v_saved;
    end if;
  else
    update public.dashboard_preferences set name=v_name,layout=v_items,filters=v_filters,
      visible_widgets=(select jsonb_agg(i->>'widget_key') from jsonb_array_elements(v_items) i),
      is_default=v_default,version=version+1,last_saved_at=now(),updated_at=now()
    where id=v_id and user_id=v_user and dashboard_key='compliance_home' returning * into v_saved;
    if not found then raise exception 'Dashboard layout not found'; end if;
  end if;

  insert into public.audit_events(actor_user_id,action,entity_type,entity_id,module_key,after_state,metadata)
  values(v_user,'dashboard_layout_saved','dashboard_preference',v_saved.id::text,'dashboard',to_jsonb(v_saved),jsonb_build_object('widget_count',jsonb_array_length(v_items),'version',v_saved.version));

  return jsonb_build_object('ok',true,'layout_id',v_saved.id,'name',v_saved.name,'is_default',v_saved.is_default,'version',v_saved.version);
end $$;

revoke all on function public.get_phase9_dashboard_v1(uuid,jsonb) from public,anon;
revoke all on function public.save_phase9_dashboard_layout_v1(jsonb) from public,anon;
grant execute on function public.get_phase9_dashboard_v1(uuid,jsonb) to authenticated,service_role;
grant execute on function public.save_phase9_dashboard_layout_v1(jsonb) to authenticated,service_role;

comment on function public.get_phase9_dashboard_v1(uuid,jsonb) is 'Returns the authenticated user dashboard catalogue, layouts, filters, live metrics and six-month trend.';

commit;
