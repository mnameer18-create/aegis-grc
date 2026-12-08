# Noventra React dashboard pilot

**Status: implementation branch / NOT RELEASED.** This pilot migrates only the existing dashboard to React + TypeScript. The Regulatory Library, Gap Assessment, Remediation, CET, Intelligence, Auth, Supabase backend and n8n remain unchanged.

## Architecture

- `src/Dashboard.tsx`: three dashboard modes: Data View, Card View, Intelligence View; live metrics only.
- `src/bridge.tsx`: `mount(node, props)` and `unmount()` exported to a single Vite IIFE browser bundle.
- `src/types.ts`: type contracts for the existing `get_phase9_dashboard_v1` RPC-shaped response and legacy callbacks.
- `src/dashboard.css`: styles namespaced under `.nr-dashboard`, responsive and reduced-motion aware.
- Legacy `index.html` loads the build outputs from `modules/react-dashboard.js` and `modules/react-dashboard.css` and mounts React **only** for `state.page==='home'`. Other pages still use their existing rendering. A missing library falls back to the unchanged legacy dashboard.
- The legacy host passes its existing `state.dashboard`, `state.access.permissions`, `state.live` clause-to-finding references and guarded navigation/refresh/save callbacks to React. No second Supabase client, JWT store, SQL migration or n8n change is introduced.

## Build

From the `dashboard-react` directory:

```bash
npm install
npm run typecheck
npm run build
```

The Vite library build emits `../modules/react-dashboard.js` and `../modules/react-dashboard.css`. They are build artifacts and **must be included in the accepted release commit**, not loaded from a CDN or an unreviewed branch.

The GitHub Actions workflow builds and uploads the two artifacts from this branch for review; **successful CI alone does not authorise release**.

## Gate and testing

1. Run CI with a pinned `package-lock.json` generated from the actual dependencies and commit the lockfile before production adoption. CI currently performs a provisional install pending this step.
2. Verify sign-in, sign-out and roleless account; confirm dashboard is denied when `page:home` is absent.
3. Compare React dashboard metrics and filters to legacy values for the same signed-in role and reporting period.
4. Switch Data → Card → Intelligence and back. The same source records must be used; no synthetic KPI substitution on failed RPCs.
5. Test widget personalisation, save and reload, layout selection and server-side permissions.
6. Test responsive desktop/tablet/mobile, keyboard navigation and contrast.
7. Verify navigation from dashboard to each permitted legacy module, and returning home; no duplicate event handlers or stale state.
8. Independent reviewer checks `docs/DEVELOPMENT_RULES.md`. Mark PASS or HOLD with evidence in `docs/ASSURANCE.md`.
9. After acceptance, **merge to main** with build assets, update `docs/BUILD_TRACKER.md` and `docs/ROLLBACK_POINTS.md`. GitHub Pages serves main; never deploy an unverified build.

**Known limitation:** Intelligence View connects only loaded regulatory clause and gap-finding foreign-key references and does not yet implement the final graph hierarchy/zoom or full cross-module links. It expressly refuses invented edges. The existing database has unverified/abbreviated regulatory text; do not infer regulatory accuracy from the UI.
