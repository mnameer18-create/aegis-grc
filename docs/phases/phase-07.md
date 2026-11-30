# Noventra Phase 7 — Regulatory CET / Control Effectiveness Testing

Phase 7 maps regulatory requirements to internal controls, executes evidence-based control testing, records tester and reviewer decisions and automatically creates remediation for ineffective controls.

## Components

- `sql/009_regulatory_cet_engine.sql` — control library, requirement mappings, CET evidence, testing/review RPCs, scoring, dashboard view and auto-remediation.
- `n8n/Noventra_Regulatory_CET_Engine_v1.json` — protected mapping, assessment, result, review, completion and controlled-test endpoints.
- Canonical `index.html` — CET is integrated natively into the existing iOS-style Noventra dock, Compliance Dashboard, Reports and Build Audit.

## Guardrails

- Only confirmed requirement-to-control mappings enter CET scope.
- Tester results remain pending until independent reviewer confirmation.
- Approved evidence is linked to the exact CET item and control.
- Assessment completion is blocked until every item is reviewed.
- Ratings are Effective, Partially Effective, Ineffective, Not Tested or Not Applicable.
- Ineffective controls automatically generate a high-severity remediation action with full CET traceability.
- Every mapping, test, review, completion and remediation decision is auditable.

## Deployment status — verified 29 November 2026

- Supabase migration `009_regulatory_cet_engine.sql` applied successfully.
- Protected workflow published as `Noventra | Regulatory CET Engine v1`.
- n8n workflow ID: `wslOqsSDWXY9kle5`.
- Six protected operations configured: map control, create assessment, record test result, review item, complete assessment and controlled lifecycle test.
- Controlled lifecycle result: 4 controls mapped, 4 test items reviewed, 3 evidence items approved, score 50%, overall rating Ineffective and 1 remediation action automatically created.
- Verified result distribution: 1 Effective, 1 Partially Effective, 1 Ineffective and 1 Not Applicable.
- Verified 14 recent immutable CET audit events across the two controlled executions.
- Canonical Noventra UI released as v0.5.0 without changing its iOS-style liquid-glass direction.

## Deployment order

1. Apply migration `009_regulatory_cet_engine.sql` in Supabase.
2. Import the n8n workflow and assign the existing protected webhook and Supabase server credentials.
3. Run the protected controlled lifecycle test.
4. Verify CET summary, evidence, auto-remediation and audit events.
5. Publish the workflow and validate the CET module inside the canonical Noventra UI.
