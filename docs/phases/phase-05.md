# Noventra Phase 5 — Action, Remediation & Evidence Management

Phase 5 converts confirmed Phase 4 gaps into controlled remediation actions and preserves a complete decision trail through evidence submission, review, date-extension approval and verified closure.

## Components

- `sql/007_remediation_evidence_engine.sql` — additive schema, guarded RPCs, work-queue view and audit history API.
- `n8n/Noventra_Remediation_Evidence_Management_v1.json` — six protected webhook operations for the remediation lifecycle.
- `remediation-evidence.html` — interactive Noventra work-queue and reviewer experience.

## Closure guardrails

- Only human-confirmed partial or non-compliant findings can become actions.
- Every action records Business Unit, owner, severity and due date.
- Evidence is held in pending review until Compliance approves or returns it.
- Date extensions do not change the effective due date without approval.
- Verified closure requires approved evidence, no pending evidence and a closure comment.
- Every lifecycle mutation writes an immutable `audit_events` record.

## Deployment order

1. Apply migration `007_remediation_evidence_engine.sql` in Supabase.
2. Import the n8n workflow and assign the existing protected webhook and Supabase server credentials.
3. Run the controlled lifecycle test.
4. Publish the workflow and deploy the UI.

## Controlled test result

Completed on 29 November 2026 against confirmed Phase 4 finding `6040ad0a-aaa3-4996-87b0-a40f53993e5b`.

- Remediation action: `94a214f9-eedb-4342-ae0e-8f328e6ac7ce`
- Evidence: one submitted, one approved, zero pending
- Date extension: approved; effective due date 31 December 2026
- Closure: verified and closed
- Audit trail: six ordered lifecycle events
- n8n workflow: published with six protected endpoints and existing server-side credentials


## Canonical evidence upload integration — completed 29 November 2026

- The evidence upload sheet in the main Noventra UI now loads eligible open remediation actions and requires the user to select a target action.
- Evidence files are stored in the private owner-bound Supabase bucket and registered as secure upload jobs.
- The shared published intake workflow verifies the user session, claims the job and invokes the protected Phase 5 evidence-submission workflow with the remediation action and signed file URL.
- The controlled integration test validated the open-action guard and completed the evidence job with owner binding and three audit events: registered, claimed and completed.
- The implementation remains inside the iOS-style Noventra shell.
