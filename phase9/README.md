# Noventra Phase 9 — Customizable Dashboard

Phase 9 turns the existing Compliance Dashboard into a user-owned operating workspace while preserving the iOS-style Noventra design.

## Delivered

- Reusable catalogue of eight operational widgets.
- Live regulatory, gap, remediation, pending-decision, overdue, evidence and CET metrics.
- Six-month compliance trend widget.
- Add/remove, drag/reorder and compact/wide/full resize controls.
- Business Unit and reporting-period filters.
- Multiple named layouts with one default layout per user.
- Authenticated save/load APIs and immutable layout-save audit events.
- Accessible move controls as an alternative to drag-and-drop.
- Responsive single-column behavior on smaller screens.

## Components

- `sql/012_customizable_dashboard.sql`
- Canonical UI integration in root `index.html`
- Master tracking in `NOVENTRA_BUILD_TRACKER.md`

## Dashboard APIs

- `get_phase9_dashboard_v1(uuid, jsonb)`
- `save_phase9_dashboard_layout_v1(jsonb)`

## Deployment order

1. Apply `012_customizable_dashboard.sql` in Supabase.
2. Refresh the canonical Noventra UI.
3. Enter Customize mode and change widget visibility, order and size.
4. Apply Business Unit and period filters.
5. Save a named default layout.
6. Reload the page and confirm the user-specific layout is restored.
7. Verify the `dashboard_layout_saved` audit event.

## Completion gate

Phase 9 is complete only after the migration, canonical UI save/reload flow and audit event are verified in the connected environment.

## Controlled verification — 30 November 2026

- Migration `012_customizable_dashboard.sql` applied successfully.
- Saved layout: `Phase 9 Acceptance`.
- Widget count: 8.
- Saved filters: 12-month period and all Business Units.
- Saved layout reloaded through `get_phase9_dashboard_v1`.
- Layout version: 1.
- Immutable `dashboard_layout_saved` audit events: 1.
