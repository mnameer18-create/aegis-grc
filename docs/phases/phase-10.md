# Noventra Phase 10 — Platform-wide Intelligence

Noventra Intelligence works across every Compliance module through one governed, source-grounded assistant.

## Scope

- Regulatory requirements and exact source citations.
- Gap assessment summaries, comparisons and draft recommendations.
- Remediation prioritisation and draft action plans.
- Evidence review assistance without autonomous validation.
- CET effectiveness analysis and draft testing recommendations.
- Workflow and dashboard analysis.
- Cross-module questions using a single structured context contract.

## Guardrails

- Regulatory claims require verified `[S1]`-style citations.
- Unknown or missing citations invalidate the response.
- No-evidence responses explicitly say that authoritative evidence was not found.
- AI outputs remain `draft` until a human approves or rejects them.
- Approval accepts the AI record only; it does not change assessments, actions, evidence, CET results or workflows.
- AI cannot close findings, approve evidence, certify controls or make regulatory submissions.
- Every AI response and human decision writes an immutable audit event.

## Components

- `sql/013_platform_intelligence.sql`
- `n8n/Noventra_Platform_Intelligence_v1.json`
- Canonical Intelligence workspace in root `index.html`

## API lifecycle

1. Verify the signed-in Supabase user from the forwarded access token.
2. Load module-specific operational context server-side.
3. Embed the question and retrieve approved regulatory chunks.
4. Generate a structured answer using regulatory and operational context.
5. Validate every citation against the retrieved source set.
6. Apply the no-evidence fallback when grounding is insufficient.
7. Store the answer, citations and draft suggestions.
8. Return the draft for explicit human review.

## Deployment order

1. Apply `013_platform_intelligence.sql` in Supabase.
2. Import and configure the n8n workflow using the existing OpenAI and Supabase server credentials.
3. Publish the protected production webhook.
4. Test a sourced regulatory question, a cross-module operational question and a no-evidence question.
5. Verify query, citation, suggestion and audit records.
6. Confirm a human approval does not mutate any operational module record.

## Connected acceptance — 30 November 2026

- Published `Noventra | Platform Intelligence v1.0 | Phase 10`, hardened through live version `v1.8`.
- Verified an all-module question can prioritise connected gaps and remediation while explicitly withholding a regulatory conclusion when no authoritative evidence matches.
- Verified a regulatory question returns exact citations to the authoritative Bank Negara Malaysia *Guidance on Beneficial Ownership*, including version, page, section and source URL.
- Excluded synthetic Phase 3 test records from authoritative source selection.
- Verified grouped citation parsing, unknown/malformed citation rejection, and suggestion removal when citation validation fails.
- Approved one governed draft with a review comment; the audit trail recorded `intelligence_response_approved`.
- Confirmed operational counts remained unchanged before and after approval: 8 gap findings, 6 actions, 1 evidence item, 4 CET items and 1 workflow definition.
