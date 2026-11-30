# Phase records

Build records written as each phase was delivered (Phase 2 has no separate record; see `../BUILD_TRACKER.md`). They are kept as written, so file paths inside them use the old layout:

| Old path | Current path |
|---|---|
| `phaseN/sql/*.sql` | `supabase/migrations/*.sql` |
| `phaseN/n8n/*.json` | `n8n/workflows/*.json` |
| `phase3/requirements-library.html` … `phase6/reminder-escalation.html` | `modules/*.html` |
| branch `noventra-…` | rollback point in `../ROLLBACK_POINTS.md` |

Verified status for every phase is in `../BUILD_TRACKER.md`.
