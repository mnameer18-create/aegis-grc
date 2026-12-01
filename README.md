# Noventra Compliance v0.10.0

AI-first compliance management in an iOS-style liquid-glass product shell. Powered by AI.

**Live app:** https://mnameer18-create.github.io/aegis-grc/ (GitHub Pages, served from `main`). Sign-in required.

## Repository layout

| Path | Contents |
|---|---|
| `index.html` | The canonical Noventra application (single page) |
| `modules/` | Workspaces embedded by `index.html` (Requirements Library, Gap Assessment, Remediation & Evidence, Reminders) |
| `supabase/migrations/` | Ordered database schema and functions, `001`–`020` |
| `supabase/functions/` | Edge Function source |
| `n8n/workflows/` | n8n workflow exports (no secrets) |
| `docs/BUILD_TRACKER.md` | Master build tracker with verified phase status |
| `docs/TEST_USERS.md` | Test logins, roles and what each can see and do |
| `docs/ASSURANCE.md` | Independent assurance findings, actions and decision log |
| `docs/DEVELOPMENT_RULES.md` | How changes are made, reviewed and released |
| `docs/ROLLBACK_POINTS.md` | Releases and rollback points with commit IDs |
| `docs/phases/` | Phase-by-phase build records |
| `archive/` | Superseded pages and the v0.3 demo. Not part of the app. |

## Architecture

Browser (`index.html`) → Supabase Auth → Supabase RPCs (`auth.uid()` checked) and protected n8n webhooks (JWT verified in the workflow) → OpenAI via server-side credentials → Supabase tables with append-only `audit_events`.

- Database: Supabase project `aegis-ai-test`, the only environment. RLS is on for every table; the browser has no direct table access.
- Automation & AI orchestration: n8n on Hostinger.
- Files: private bucket `noventra-compliance-files` (25 MB limit, MIME allowlist).
- Secrets stay in Supabase and n8n. Only the Supabase publishable key appears in the browser, which is by design.

## Status

Role-based access (v0.10.0): each login sees only the screens, data and actions its role permits, enforced in the database. See `docs/TEST_USERS.md`. Phases 1–10 are connected in the canonical application. Phases 3–7 now use authenticated live-data RPCs and audited user actions instead of the archived sample workspaces. See `docs/BUILD_TRACKER.md`.

New phases are on hold until the consolidation actions in `docs/ASSURANCE.md` are closed. Next planned: Phase 11 — Reporting, Management Information & Exports.

## Versions

Every release and rollback point is listed with its commit in `docs/ROLLBACK_POINTS.md` (v0.9.1 = live Phase 3–7 consolidation). All of them are part of `main`'s history.

Design baseline: the iOS-style direction (liquid-glass surfaces, soft gradients, floating dock, rounded sheets, subtle motion) is preserved unless explicitly approved otherwise.
