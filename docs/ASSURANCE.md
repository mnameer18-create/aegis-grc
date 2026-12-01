# Noventra Development Assurance — Findings, Actions & Decisions

Independent technical assurance of Noventra (GitHub, Supabase, n8n, live app).
Last updated: 1 Dec 2026 (MYT). Development gate: **HOLD on new phases** until consolidation actions C1–C4 are closed.

## Environment
| Component | Identifier | Notes |
|---|---|---|
| GitHub | `mnameer18-create/aegis-grc` (public), `main` | GitHub Pages serves `main` |
| Supabase | `aegis-ai-test` (ref `ekndgnhiivfoczewmgpz`), ap-northeast-1, Postgres 17 | Only environment. 34 tables, 51 functions, 1 Edge Function, 1 private bucket, 2 users |
| n8n | `woolly-mediumblue-frog-03.hostingersite.com` | 7 Noventra, 3 AEGIS (legacy), 3 ReplyFlow (unrelated project) workflows |

## Actions

| # | Action | Finding | Timing | Status |
|---|---|---|---|---|
| A1 | Revoke anon/public EXECUTE on 17 legacy RPCs | NOV-001 | Now | ✅ Done 30 Nov (migration 015) |
| A2/A3 | Make the 17 workflow RPCs server-only (service_role) | NOV-001, NOV-003 | Now | ✅ Done 30 Nov (migration 016). Verified: anon 0/17, authenticated 0/17, service_role 17/17 |
| A4 | Enforce append-only `audit_events` | NOV-002 | Before pilot | ✅ Done 30 Nov (migration 016). Verified: UPDATE rejected; 78 rows intact |
| A6 | All schema changes as numbered migrations in the repo | NOV-004 | Now | ✅ In place. Repo represents all 51 live functions; rule in `DEVELOPMENT_RULES.md` |
| A13 | Serve the real app from GitHub Pages | NOV-013 | Now | ✅ `main` now holds v0.9 |
| A15 | Single source of truth on `main`; backup branches replaced by `docs/ROLLBACK_POINTS.md` | NOV-014 | Now | ✅ Done 1 Dec |
| A16 | Correct phase statuses | NOV-015 | Now | ✅ Tracker corrected (Phases 3–7 → 🟡) |
| C1 | Connect Phase 3–7 workspaces to live data and actions using JWT-verified flows | NOV-015, NOV-009 | Before pilot | ✅ Done 1 Dec (migration 017 + canonical v0.9.1). Authenticated read/action RPCs derive identity from `auth.uid()` |
| C2 | Per-workflow webhook keys; move user-triggered actions to JWT-verified webhooks | NOV-009 | Before pilot | Open |
| C3 | n8n error workflow with alerting on all Noventra workflows | NOV-010 | Before pilot | Open |
| C4 | Load the regulatory corpus (BNM documents → chunks) and re-test Phase 10 retrieval | NOV-018 | Before pilot | Open |
| A5 | Remove test/seed functions from the live database, or create a separate dev project | NOV-003, NOV-005 | Before pilot | Open — owner decision |
| A7 | Enable leaked-password protection (Supabase Auth) | NOV-007 | Before pilot | Open — owner (dashboard setting) |
| A8 | Retire the Phase 2 AI path (Edge Function `aegis-ai` + n8n "Compliance AI Assistant v0.1") | NOV-008, NOV-016 | Before pilot | Open — owner decision |
| A11 | Confirm ReplyFlow does not share credentials with Noventra | NOV-011 | Before pilot | Open |
| A12 | Delete leftover "Temporary protected webhook probe" workflow | NOV-012 | Later | Open |
| A14 | Decide the tenancy model | NOV-006 | Before production | Open — owner decision |
| A17 | Pin supabase-js to an exact version with an SRI hash | NOV-017 | Before pilot | Open |
| A18 | Export the two unexported n8n workflows, or delete them (A8/A12) | NOV-019 | Later | Open |

## Findings

| ID | Finding | Severity | Status |
|---|---|---|---|
| NOV-001 | 17 SECURITY DEFINER RPCs were callable without sign-in and accepted reviewer/approver IDs from the caller, so approvals and audit attribution could be forged. | Critical (pilot) | ✅ Resolved: server-only. Residual risk moves to NOV-009 |
| NOV-002 | `audit_events` was described as immutable but not enforced; browser roles also held TRUNCATE. | High | ✅ Resolved |
| NOV-003 | Test/seed functions run against the only database. | Medium | Mitigated (server-only); removal open (A5) |
| NOV-004 | Database had no migration history; SQL applied manually. *Corrected 1 Dec: SQL and workflow exports did exist, on the development branch.* Two functions had drifted. | Medium | ✅ Resolved (drift reconciled in 014) |
| NOV-005 | Single environment for development, testing and any pilot. | Medium | Open — decision |
| NOV-006 | No tenant/organisation model. | Observation | Open — decision |
| NOV-007 | Leaked-password protection disabled. | Low | Open |
| NOV-008 | Legacy "Compliance AI Assistant v0.1" still published (no RAG, no identity, no audit). | Medium | Open |
| NOV-009 | Header-auth webhooks share one static key and accept actor IDs in the payload. Anyone holding the key can act as any user on Phase 4/5/7 actions. | Medium now / High before pilot | Open |
| NOV-010 | No n8n error workflow or alerting. | Medium | Open |
| NOV-011 | Unrelated ReplyFlow workflows share the n8n instance. | Low | Open |
| NOV-012 | Leftover test webhook workflow. | Low | Open |
| NOV-013 | GitHub Pages served the old v0.3 demo; the real app was reachable only via htmlpreview links. | Medium | ✅ Resolved |
| NOV-014 | *Corrected 1 Dec:* the live app was in the repo, but on side branch `noventra-phase1-foundation`, with `main` on a divergent old line and 11 backup branches. | High | ✅ Resolved |
| NOV-015 | Phase 3–7 workspaces were static pages: no live data, review, closure or CET actions from the UI. | Medium | ✅ Resolved in v0.9.1; archived sample pages are no longer rendered |
| NOV-016 | Three AI paths (Edge Function → n8n v0.1; Phase 4 gap engine; Phase 10 intelligence). | Medium | Open (A8) |
| NOV-017 | supabase-js loaded as floating `@2` without an integrity hash. | Low | Open |
| NOV-018 | Regulatory RAG corpus holds 1 chunk, so Phase 10 citations have almost nothing to retrieve from. | Medium | Open (C4) |
| NOV-019 | Two live n8n workflows have no export in the repo. | Low | Open |

## Verification evidence (30 Nov – 1 Dec 2026)
- Supabase security advisor: the "anon can execute SECURITY DEFINER" lint is cleared. Remaining advisories: RLS-enabled-no-policy (intended: RPC-only access), authenticated SECURITY DEFINER functions (Phase 3 upload and 8–10 RPCs, which check `auth.uid()`), leaked-password protection (A7).
- API logs: n8n uses the service-role key; the browser uses the publishable key with a signed-in session.
- Drift baseline: the original 41 public functions matched the repository; migration 017 adds the 10 live-workspace functions now applied and tracked in the repository.
- Secret scan of full git history (all branches): no secret keys or tokens found.
- Migration 017 authenticated-workspace acceptance: signed-in role returned 5 regulatory documents, 14 clauses, 8 gap findings, 6 remediation actions, 13 reminders and 4 CET items; anon has no EXECUTE grant.

## Decision log
| Date | Decision | By |
|---|---|---|
| 30 Nov 2026 | `aegis-ai-test` confirmed as the Noventra backend and only environment | Owner |
| 30 Nov 2026 | NOV-001: quick fix now, full fix next | Owner |
| 30 Nov 2026 | New phases paused for a consolidation sprint | Owner |
| 30 Nov 2026 | Claude given full rights to consolidate the repo and apply fixes without per-change approval | Owner |
| 30 Nov 2026 | A2/A3 implemented as server-only grants instead of rewriting functions (no caller in the app; zero breakage) | Claude |
| 1 Dec 2026 | Development branch merged into `main` without rewriting history; backup branches replaced by commit-referenced rollback points (tag push not permitted from this session) | Claude |
| 1 Dec 2026 | Phase 3–7 user actions moved to authenticated browser RPC wrappers that derive the actor from `auth.uid()`; workflow-only RPCs remain service-role only | ChatGPT |
