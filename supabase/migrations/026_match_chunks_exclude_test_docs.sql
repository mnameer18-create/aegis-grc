-- 026: exclude synthetic/test documents from vector retrieval (C4 follow-up).
-- Same test-document rule as 022/024/025. Body otherwise unchanged.
create or replace function public.match_regulatory_chunks(
  query_embedding extensions.vector(1536),
  match_count integer default 6,
  min_similarity double precision default 0.55,
  filter_document_ids uuid[] default null::uuid[])
returns table(chunk_id bigint, document_id uuid, document_title text, source_org text, source_url text,
  version_label text, effective_date date, chunk_index integer, page_number integer, section_title text,
  content text, similarity double precision)
language sql
stable
set search_path to 'public', 'extensions'
as $function$
  select
    c.id as chunk_id,
    d.id as document_id,
    d.title as document_title,
    d.source_org,
    d.source_url,
    d.version_label,
    d.effective_date,
    c.chunk_index,
    c.page_number,
    c.section_title,
    c.content,
    1 - (c.embedding <=> query_embedding) as similarity
  from public.regulatory_chunks c
  join public.regulatory_documents d on d.id = c.document_id
  where
    d.status = 'active'
    and coalesce(d.document_code,'') !~* '(NOVENTRA|WF|AI)[-_ ]?TEST|AEGIS'
    and coalesce(d.title,'') !~* '(NOVENTRA|WF|AI)[-_ ]?TEST|synthetic test|workflow test|controlled .*test|^AEGIS'
    and (filter_document_ids is null or c.document_id = any(filter_document_ids))
    and 1 - (c.embedding <=> query_embedding) >= min_similarity
  order by c.embedding <=> query_embedding
  limit greatest(1, least(match_count, 20));
$function$;

revoke all on function public.match_regulatory_chunks(extensions.vector, integer, double precision, uuid[]) from public, anon, authenticated;
grant execute on function public.match_regulatory_chunks(extensions.vector, integer, double precision, uuid[]) to service_role;
