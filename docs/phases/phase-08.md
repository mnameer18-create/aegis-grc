# Noventra Phase 8 — Configurable Workflow & Form Builder

**Status:** Complete and verified.

## Delivered

- Native Workflow & Form Builder inside the canonical Noventra shell.
- Ordered approval steps with role, Business Unit and dynamic approver types.
- Conditional routing rules using workflow context fields and risk values.
- Reusable form templates with supported field types:
  - text and long text
  - number and date
  - select and checkbox
  - file evidence
  - user and Business Unit
- Immutable version history for workflow and form templates.
- Draft and publish lifecycle with previous published versions archived automatically.
- Optional form-to-workflow linking.
- Authenticated, guarded Supabase RPCs.
- Audit events for every save and publication.
- Responsive editing experience that preserves the iOS-style Noventra design.

## Components

- `phase8/sql/011_workflow_form_builder.sql`
- Canonical UI integration in root `index.html`
- Master tracking in `NOVENTRA_BUILD_TRACKER.md`

## Data model

Phase 8 extends the existing `workflow_definitions` and `workflow_approval_steps` foundation and adds:

- `form_templates`
- `form_template_versions`
- workflow template keys, status, form links, routing rules and publication metadata

Direct table access remains restricted. Authenticated users use security-definer RPCs that validate the payload and write audit events.

## Builder APIs

- `get_phase8_builder_workspace_v1()`
- `save_form_template_v1(jsonb)`
- `publish_form_template_v1(uuid)`
- `save_workflow_template_v1(jsonb)`
- `publish_workflow_template_v1(uuid)`

## Deployment order

1. Apply `011_workflow_form_builder.sql` in Supabase.
2. Refresh the canonical Noventra UI.
3. Create and publish one controlled form template.
4. Create and publish one workflow template linked to that form.
5. Verify the latest versions, approval steps, routing rule and audit events.
6. Mark Phase 8 complete in the master build tracker.

## Completion gate

Phase 8 is complete only after the database migration, canonical UI flow and controlled audit verification are all confirmed.


## Controlled verification — 30 November 2026

A controlled high-risk remediation form and approval workflow were created through the authenticated Phase 8 APIs and published successfully.

- Form template: published, version 1
- Form schema: 3 fields covering text, risk selection and file evidence
- Workflow template: published, version 1
- Approval routing: 2 ordered steps
- Conditional routing: 1 high-risk rule to Head of Compliance approval
- Form-to-workflow link: verified
- Audit trail: 4 immutable events covering form save, form publish, workflow save and workflow publish
- Canonical Noventra Builder workspace: integrated in v0.7.0
