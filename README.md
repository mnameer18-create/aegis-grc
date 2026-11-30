# Noventra Compliance v0.9.0 Candidate

AI-first compliance management in an iOS-style liquid-glass product shell.

## Current build position

Phases 1–9 are complete on branch `noventra-phase1-foundation`. Phase 10 is integrated and awaiting workflow publication and connected acceptance verification. The master status and acceptance evidence are maintained in [NOVENTRA_BUILD_TRACKER.md](NOVENTRA_BUILD_TRACKER.md).

## Integrated capability

- Authenticated Supabase application access
- Regulatory document ingestion and requirements library
- AI-assisted clause extraction with human review
- Internal policy/SOP/process gap assessment
- Remediation actions, evidence review, extensions and verified closure
- Reminder and escalation engine
- Regulatory CET and automatic remediation creation
- Immutable audit events across controlled lifecycle changes
- Private, owner-bound file storage for regulatory PDFs, internal documents and remediation evidence
- Published n8n secure-upload router connecting the canonical UI to the Phase 3–5 workflows
- Configurable, versioned workflow and form builder with conditional approval routing
- User-specific dashboard widgets, layouts, filters, reordering and resizing
- Governed platform-wide Intelligence with exact citations and human review

## Architecture

- Canonical UI: `index.html`
- Database, RLS, RPC and audit layer: Supabase
- Protected automation and AI orchestration: n8n
- AI extraction and grounded assistance: OpenAI through server-side credentials
- Secure upload bucket: `noventra-compliance-files` (private; 25 MB limit; MIME allowlist)

Secrets remain server-side and are not stored in the repository or browser source.

## Version control

- Current UI candidate: Noventra v0.9.0
- Development branch: `noventra-phase1-foundation`
- Pre-integration rollback: `noventra-pre-phase345-integration-2026-11-29`
- Pre-Phase 8 rollback: `noventra-pre-phase8-2026-11-30`
- Pre-Phase 9 rollback: `noventra-pre-phase9-2026-11-30`
- Pre-Phase 10 rollback: `noventra-pre-phase10-2026-11-30`

The original iOS-style Noventra direction—liquid-glass surfaces, soft gradients, floating dock, rounded sheets and subtle motion—remains the design baseline.

## Next phase

Complete Phase 10 workflow publication and controlled acceptance, then begin Phase 11 — Reporting, Management Information & Exports.
