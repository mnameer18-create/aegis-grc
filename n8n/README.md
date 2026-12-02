# n8n workflows

Exports of the Noventra workflows running on the Hostinger n8n instance. Credentials are referenced by name only; secret values live in n8n and never in this repository.

| File | Live workflow | Trigger / caller | Status |
|---|---|---|---|
| `Noventra_Automatic_BNM_PDF_Ingestion_v1.json` | Noventra \| Automatic BNM PDF Ingestion v1.0 \| Phase 3 | Header-auth webhook | Published |
| `Noventra_Secure_Upload_Intake_v1.json` | Noventra \| Secure Upload Intake v1 \| Phases 3–5 | App (JWT verified in workflow) | Published |
| `Noventra_AI_Gap_Assessment_Engine_v1.json` | Noventra \| AI Gap Assessment Engine v1.0 \| Phase 4 | Header-auth webhooks | Published |
| `Noventra_Remediation_Evidence_Management_v1.json` | Noventra \| Remediation & Evidence Management v1 | Header-auth webhooks | Published |
| `Noventra_Reminder_Escalation_Engine_v1.json` | Noventra \| Reminder Due Date & Escalation Engine v1 | Daily schedule + header-auth webhook | Published |
| `Noventra_Regulatory_CET_Engine_v1.json` | Noventra \| Regulatory CET Engine v1 | Header-auth webhooks | Published |
| `Noventra_Platform_Intelligence_v1.json` | Noventra \| Platform Intelligence v1.0 \| Phase 10 | App (JWT verified in workflow) | Published |
| `Noventra_Error_Alerts_v1.json` | Noventra \| Error Alerts v1 | Error Trigger (Error Workflow of all 7 Noventra workflows) → `log_workflow_error_v1` | Published |
| `Noventra_C4_Clause_Embedding_Loader_v1.json` | Noventra \| C4 Clause Embedding Loader v1 (one-off) | GET webhook; embeds eligible clauses into `regulatory_chunks` (idempotent) | Not published (run 2 Dec) |
| `AEGIS_RAG_Ingestion_v01.json` | AEGIS \| RAG Document Ingestion v0.1 \| Protected Test | Header-auth webhook | Not published (legacy) |
| `AEGIS_RAG_Query_v01.json` | — | — | Not present on the instance (legacy) |

Not exported yet (live only): `AEGIS | Compliance AI Assistant v0.1 | Protected Test` (legacy Phase 2 path, called by the `aegis-ai` Edge Function) and `AEGIS | Temporary protected webhook probe` (leftover test). See `docs/ASSURANCE.md`.

**Rule:** whenever a workflow changes in n8n, re-export it here in the same commit as any related SQL change.

## Shared-key webhooks (C2, 2 Dec 2026)
Deactivated (unused by the app): Remediation Create Action, Review Evidence, Request Extension, Review Extension, Verify Closure; CET Record Result, Review Item, Complete, Phase 7 Controlled Test; Gap Finding Review. Active webhooks now use separate keys: **Noventra Internal Call Key** — Submit Evidence and Gap Assessment (called only by Secure Upload Intake, whose two caller nodes use the same key); **Noventra Operator Key** — CET Map Control, CET Create Assessment, Reminder cycle (manual), BNM PDF ingest, regulatory ingest. The shared key remains only on deactivated nodes and legacy AEGIS workflows.

## v0.10.1 cleanup candidate
The committed exports for `Noventra_Secure_Upload_Intake_v1.json` and `Noventra_AI_Gap_Assessment_Engine_v1.json` now require verbatim regulatory/source evidence handling and explicit-source S/G classification. These repository exports must be imported/published to the live n8n instance and re-tested before independent assurance can PASS the cleanup.
