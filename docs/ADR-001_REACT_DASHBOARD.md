# ADR-001 — React + TypeScript dashboard within the legacy Noventra shell

**Date:** 8 December 2026  
**Status:** APPROVED FOR PILOT; NOT YET APPROVED FOR RELEASE.  
**Owner decision:** Migrate only Dashboard first to React + TypeScript and compare appearance/behaviour before any other module moves.

## Decision

Use React 19, TypeScript and Vite library mode to render **only the Dashboard** into a mount point owned by the current Noventra `index.html`. Existing app remains responsible for authentication, Supabase client, roles/permissions, the other module pages, global navigation and controlled actions.

This follows the incremental-React pattern documented at https://react.dev/learn/add-react-to-an-existing-project . It avoids a parallel login/session stack and new database infrastructure.

## Explicit non-goals

No immediate React rewrite of Regulatory Library, Gap Assessment, Remediation, CET, Reporting or AI. No Next.js, new Python backend, new ORM or new cloud hosting. Do not replace Supabase or n8n. No backend schema/data changes in this pilot.

## Security and compatibility

The legacy host passes only data from existing authorised RPCs and its current permission list. Button navigation is checked again through `canPage` on the host. All mutations remain on existing server-authorised RPCs; React never uses a service role key or directly queries protected tables. A roleless user receives no dashboard because the host never mounts it without the original home permission.

Build assets must be same-origin static GitHub Pages files. The bundle must contain no runtime secrets. The old dashboard is an emergency fallback if the compiled bundle is unavailable.

## Acceptance before merge

Successful `tsc` + Vite build, independent code review, live signed-in browser functional/role tests, legacy non-dashboard regression, screenshot comparison, no fake KPI fallback. CI build artifacts and a committed lockfile are required. Any failing test => HOLD. This is an incremental architecture experiment, not a blanket approval to migrate the entire frontend.
