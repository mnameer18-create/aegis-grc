-- 025: service-role-only read of eligible regulatory clauses for embedding (C4).
-- regulatory_clauses stays RPC-only (no table grant to service_role); this function
-- exposes only what the clause-embedding loader needs, excluding test/AEGIS documents.
create or replace function public.get_clause_embedding_source_v1()
returns setof jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'id', c.id,
    'document_id', c.document_id,
    'clause_number', c.clause_number,
    'clause_title', c.clause_title,
    'section_title', c.section_title,
    'page_start', c.page_start,
    'requirement_text', c.requirement_text,
    'guidance_text', c.guidance_text,
    'review_status', c.review_status,
    'regulatory_documents', jsonb_build_object(
      'document_code', d.document_code, 'title', d.title, 'status', d.status))
  from public.regulatory_clauses c
  join public.regulatory_documents d on d.id = c.document_id
  where d.status = 'active'
    and coalesce(d.document_code,'') !~* '(NOVENTRA|WF|AI)[-_ ]?TEST|AEGIS'
    and coalesce(d.title,'') !~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test|controlled .*test|^AEGIS'
  order by d.document_code, c.clause_number;
$$;

revoke all on function public.get_clause_embedding_source_v1() from public, anon, authenticated;
grant execute on function public.get_clause_embedding_source_v1() to service_role;
