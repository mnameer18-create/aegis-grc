# Noventra Development Rules

These rules apply to every change, whoever makes it (ChatGPT, Claude or a person).

## 1. One source of truth
- `main` is what runs. GitHub Pages serves `main`, so a commit to `main` is a release.
- Do not deliver work as htmlpreview links, standalone files or long-lived side branches.
- Work on a short branch named `phase-NN-<topic>` or `fix-<topic>`, then merge it into `main` once it passes the gate (section 5).

## 2. Every change is complete in one commit set
A phase or fix is delivered with all of its parts together:
- UI changes in `index.html` or `modules/`
- Database changes as a new numbered file in `supabase/migrations/` (next number: `027`), applied as a Supabase migration, never through the SQL editor alone
- Updated n8n exports in `n8n/workflows/` for any workflow changed in n8n
- Status updated in `docs/BUILD_TRACKER.md`

## 3. Security baseline for new code
- A browser-callable RPC must identify the user with `auth.uid()`. It never accepts a user, reviewer or approver ID as a parameter.
- Workflow-only RPCs are granted to `service_role` only, never to `anon` or `authenticated`.
- Every new function must end its migration with `revoke execute ... from public, anon` (Supabase grants anon EXECUTE on new functions by default), then grant only what is needed.
- New tables: RLS on. The browser accesses data through RPCs, not tables.
- n8n webhooks called by the app must verify the Supabase JWT (follow the Phase 10 and Secure Upload pattern).
- Never write to, update or delete from `audit_events` outside an insert in a controlled function. It is append-only.
- No secrets in the repository or browser code. Only the Supabase publishable key may appear.
- Test and seed functions must not be callable by browser roles.
- Every new browser-callable RPC must start with `perform public.require_app_permission(...)`, and Business Unit data must be scoped with `require_action_in_scope` or an equivalent filter. Add new permissions to `role_permissions` in the same migration and gate the matching button with a `body:not(.can-<permission>)` rule in `index.html`.
- Maker-checker is enforced by database triggers (migration 018). Never bypass them; any new review step must record both the maker and the reviewer.

## 4. Definition of done
A phase is ✅ only when its backend, UI integration with live data, end-to-end user flow and audit trail are all verified. A static or sample-data screen is 🟡, never ✅.

## 5. Release gate
Before merging to `main`, the change is reviewed against these rules and given one of:
- **PASS** — merge
- **PASS WITH CONDITIONS** — merge; the listed actions are tracked in `docs/ASSURANCE.md`
- **HOLD** — fix first
- **NOT VERIFIED** — not enough evidence; do not merge

## 6. Versions
Record each release on `main` (`v0.10.0`, …) with its commit in `docs/ROLLBACK_POINTS.md`. Rollback points are commits on `main`, not separate branches.
