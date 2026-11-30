-- 014 — Reconcile repository with live database (assurance drift check, 30 Nov 2026)
--
-- A drift check compared every public function in Supabase project aegis-ai-test
-- with migrations 001–013. 38 of 40 matched. These two did not:
--   * ingest_internal_document_v1 — live version differs from 006_gap_assessment_engine.sql
--   * prepare_gap_assessment_context_v1 — present live, missing from the repository
-- The definitions below are captured verbatim from the live database (pg_get_functiondef),
-- so re-applying this file is a no-op against the current database.

CREATE OR REPLACE FUNCTION public.ingest_internal_document_v1(p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_existing_id uuid;
  v_document_id uuid;
  v_title text;
  v_document_code text;
  v_document_type text;
  v_checksum text;
  v_sections jsonb;
  v_section_count integer := 0;
  v_request_id text;
begin
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'payload must be a JSON object';
  end if;

  v_request_id := nullif(btrim(p_payload->>'request_id'), '');

  if nullif(p_payload->>'internal_document_id', '') is not null then
    v_document_id := (p_payload->>'internal_document_id')::uuid;
    select id into v_existing_id from public.internal_documents where id = v_document_id;
    if v_existing_id is null then raise exception 'selected internal document does not exist'; end if;
    select count(*)::integer into v_section_count
      from public.internal_document_sections where internal_document_id = v_document_id;
    return jsonb_build_object('ok', true, 'selected', true, 'duplicate', false,
      'internal_document_id', v_document_id, 'sections_stored', v_section_count);
  end if;

  v_title := nullif(btrim(p_payload->>'title'), '');
  v_document_code := nullif(btrim(p_payload->>'document_code'), '');
  v_document_type := lower(coalesce(nullif(btrim(p_payload->>'document_type'), ''), 'policy'));
  if v_title is null then raise exception 'internal document title is required'; end if;
  if v_document_type not in ('policy','sop','osopm','process') then
    raise exception 'document_type must be policy, sop, osopm, or process';
  end if;

  v_sections := p_payload->'sections';
  if jsonb_typeof(v_sections) <> 'array' or jsonb_array_length(v_sections) = 0 then
    if nullif(btrim(p_payload->>'content'), '') is null then
      raise exception 'content or a non-empty sections array is required';
    end if;
    v_sections := jsonb_build_array(jsonb_build_object(
      'section_number','FULL','section_title','Complete document',
      'page_start',1,'page_end',1,'content',p_payload->>'content',
      'extraction_confidence',1,'review_status','confirmed'
    ));
  end if;

  v_checksum := lower(nullif(btrim(p_payload->>'checksum_sha256'), ''));
  if v_checksum is null then
    v_checksum := encode(digest(v_title || '|' || coalesce(v_document_code,'') || '|' || v_sections::text, 'sha256'), 'hex');
  end if;

  select id into v_existing_id
    from public.internal_documents
   where checksum_sha256 = v_checksum
   limit 1;

  if v_existing_id is not null then
    select count(*)::integer into v_section_count
      from public.internal_document_sections where internal_document_id = v_existing_id;
    return jsonb_build_object('ok', true, 'selected', false, 'duplicate', true,
      'internal_document_id', v_existing_id, 'sections_stored', v_section_count);
  end if;

  insert into public.internal_documents (
    title, document_code, document_type, owner_business_unit, version_label,
    approval_date, effective_date, review_date, status, file_name, storage_path,
    checksum_sha256, ingestion_status, metadata
  ) values (
    v_title, v_document_code, v_document_type,
    nullif(btrim(p_payload->>'owner_business_unit'), ''),
    nullif(btrim(p_payload->>'version_label'), ''),
    nullif(p_payload->>'approval_date','')::date,
    nullif(p_payload->>'effective_date','')::date,
    nullif(p_payload->>'review_date','')::date,
    coalesce(nullif(btrim(p_payload->>'status'), ''), 'active'),
    nullif(btrim(p_payload->>'file_name'), ''),
    nullif(btrim(p_payload->>'storage_path'), ''),
    v_checksum, 'complete',
    coalesce(p_payload->'metadata','{}'::jsonb) || jsonb_build_object('request_id',v_request_id)
  ) returning id into v_document_id;

  insert into public.internal_document_sections (
    internal_document_id, section_number, section_title, page_start, page_end,
    content, extraction_confidence, review_status, metadata
  )
  select v_document_id,
    nullif(btrim(s.item->>'section_number'),''),
    nullif(btrim(s.item->>'section_title'),''),
    case when s.item->>'page_start' ~ '^[0-9]+$' then (s.item->>'page_start')::integer end,
    case when s.item->>'page_end' ~ '^[0-9]+$' then (s.item->>'page_end')::integer end,
    nullif(btrim(s.item->>'content'),''),
    case when coalesce(s.item->>'extraction_confidence',s.item->>'confidence') ~ '^(0(\.[0-9]+)?|1(\.0+)?)$'
      then coalesce(s.item->>'extraction_confidence',s.item->>'confidence')::numeric(5,4) else null end,
    case when lower(coalesce(s.item->>'review_status','')) in ('ai_extracted','review_required','confirmed')
      then lower(s.item->>'review_status') else 'review_required' end,
    coalesce(s.item->'metadata','{}'::jsonb)
  from jsonb_array_elements(v_sections) with ordinality as s(item, ordinality)
  where nullif(btrim(s.item->>'content'),'') is not null;

  get diagnostics v_section_count = row_count;
  if v_section_count = 0 then raise exception 'no internal sections contained content'; end if;

  insert into public.audit_events (
    actor_type, action, entity_type, entity_id, module_key, request_id, after_state, metadata
  ) values (
    'workflow','internal_document_ingested','internal_document',v_document_id::text,
    'compliance_gap_assessment',v_request_id,
    jsonb_build_object('title',v_title,'document_type',v_document_type,'sections_stored',v_section_count),
    jsonb_build_object('source','ingest_internal_document_v1')
  );

  return jsonb_build_object('ok', true, 'selected', false, 'duplicate', false,
    'internal_document_id', v_document_id, 'sections_stored', v_section_count,
    'title', v_title, 'document_type', v_document_type);
end;
$function$;

CREATE OR REPLACE FUNCTION public.prepare_gap_assessment_context_v1(p_regulatory_document_code text, p_internal_document_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_regulatory_document_id uuid;
  v_version_id uuid;
  v_internal_title text;
  v_clauses jsonb;
  v_sections jsonb;
begin
  select d.id, v.id into v_regulatory_document_id, v_version_id
    from public.regulatory_documents d
    left join public.regulatory_document_versions v on v.document_id=d.id and v.is_current=true
   where d.document_code=p_regulatory_document_code
   order by v.created_at desc nulls last
   limit 1;
  if v_regulatory_document_id is null then raise exception 'regulatory document code not found'; end if;

  select title into v_internal_title from public.internal_documents where id=p_internal_document_id;
  if v_internal_title is null then raise exception 'internal document not found'; end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'regulatory_clause_id',c.id,'clause_number',c.clause_number,'clause_title',c.clause_title,
    'classification',c.classification,'requirement_text',c.requirement_text,
    'guidance_text',c.guidance_text,'page_start',c.page_start,'page_end',c.page_end,
    'review_status',c.review_status
  ) order by c.clause_number),'[]'::jsonb) into v_clauses
  from public.regulatory_clauses c
  where c.document_id=v_regulatory_document_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'internal_document_section_id',s.id,'section_number',s.section_number,
    'section_title',s.section_title,'content',s.content,
    'page_start',s.page_start,'page_end',s.page_end,'review_status',s.review_status
  ) order by s.section_number),'[]'::jsonb) into v_sections
  from public.internal_document_sections s
  where s.internal_document_id=p_internal_document_id;

  if jsonb_array_length(v_clauses)=0 then raise exception 'regulatory document has no clauses'; end if;
  if jsonb_array_length(v_sections)=0 then raise exception 'internal document has no sections'; end if;

  return jsonb_build_object(
    'ok',true,'regulatory_document_id',v_regulatory_document_id,
    'regulatory_document_version_id',v_version_id,
    'regulatory_document_code',p_regulatory_document_code,
    'internal_document_id',p_internal_document_id,'internal_document_title',v_internal_title,
    'clauses',v_clauses,'internal_sections',v_sections
  );
end;
$function$;

-- Live privileges for both functions: service_role (and owner) only.
REVOKE ALL ON FUNCTION public.ingest_internal_document_v1(jsonb) FROM public, anon, authenticated;
REVOKE ALL ON FUNCTION public.prepare_gap_assessment_context_v1(text, uuid) FROM public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ingest_internal_document_v1(jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION public.prepare_gap_assessment_context_v1(text, uuid) TO service_role;
