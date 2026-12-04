# Noventra — Client presentation and independent trial release plan

**Date:** Friday, 4 December 2026 (MYT)  
**Owner's confirmed decisions:** Compliance/Risk Management audience; 15-minute presentation on 4 Dec; independent client trial access targeted 7–11 Dec; Noventra-only branding; synthetic internal documents and demo data.  
**Decision:** **Time-boxed demonstration release**. This does **not** waive Product Blueprint v1.0 security, data isolation or human governance standards. No client login or external invitation is authorised until gate D0 below has passed.

## 1. Deliverables for today

A 12-slide Noventra client introduction deck was prepared as PowerPoint and PDF, outside the public repo. It uses **vector UI concept redraws**, not captured screenshots. Slide 4 is labelled an existing-implementation *model*, not an actual screenshot; slides 5–10 distinguish vision from existing foundation. The deck is for discussions; not evidence that all functions are shipped or pilot-certified. No actual client data, passwords or private materials are included.

Talking points:
- Regulatory obligations → gap evidence → findings/actions → CET → management oversight.
- Existing baseline: role sign-in/permission framework, 43 stored regulatory clause rows, 8 gap findings, 6 remediation actions, 37 indexed chunks and live dashboard foundation. These are historical counts in the development database, *not* client records and *not* completeness acceptance.
- Planned/unfinished: complete verbatim regulation extraction (REG-02/NOV-030), multi-document gap engine, distinct insufficient-evidence outcome, automatic BU mapping, CET programme authoring, proper management reports and four exports, three presentation modes and contextual AI task execution.
- AI is an assistant, not an independent approver. User decisions are auditable.
- Client trial remains *subject to acceptance and security verification*. No promise of 39 completed blueprint requirements next week.

## 2. Trial boundary: what to deliver first

**D0 — Minimum safe independent experience** (all mandatory):
1. A **dedicated trial environment** with a separately provisioned Supabase project/database and storage; its roles, files, indexes and users cannot access `aegis-ai-test` or ReplyFlow. Deployment location and permitted data flows must be recorded; Malaysia region remains a production requirement, not an unverified claim.
2. Separate trial frontend configuration/URL and n8n endpoints/credentials or equivalent safely isolated processing; do not reuse live development secrets or public write endpoints.
3. Individually attributable time-limited trial credentials and a **read-only reviewer** role, or explicitly scoped synthetic-test action roles after independent checks. No default Admin access. Test roleless and BU-denied paths, successful logout and session handling.
4. Seed **fictional organisation data**, BNM BCM reference if processing is permitted, fictional internal BCM Policy and IT Recovery SOP, synthetic findings, CET and dashboard metrics. Make synthetic status unmistakable and never show development names, real customer data or shared production records.
5. Disable capabilities not independently tested, especially external webhook operator actions, uncontrolled uploads, privileged approval/closure and AI writeback. Use deterministic read-only prepared records for unavailable paths, explicitly labelled demo previews. No misleading fake live completion.
6. Complete an independent access/permission audit and G4 for the **exact screens/roles exposed**. Verify audit records, session isolation, private file access, rate limits, safe credential distribution and a clean teardown path.
7. Owner approves a release checklist with scope, limitations, access duration, support contact, data retention and revocation procedure. Only then send login details.

**Preferred trial experience** (if each path passes): Dashboard → Regulatory Library → chosen BNM BCM PD → prepared (or working) gap review with two fictional documents → linked findings/remediation → CET review → Management view. If a specific action fails acceptance, display it as *preview only* or remove it from client permissions; do not grant extra rights to bypass.

## 3. Synthetic dataset prepared off-platform

- `Noventra_Synthetic_BCM_Policy.pdf` — fictional Board oversight, annual RA/BIA, recovery objective policy, intentionally incomplete test scheduling/evidence.
- `Noventra_Synthetic_IT_Recovery_SOP.pdf` — fictional RTO 6 h against MTD 4 h, intentionally contradictory to the policy and the cited BCM recovery principle, with missing proof of actual tests.
- `Noventra_Synthetic_Expected_Results.md` — expected evidence-based classification, traceability and human-review checks.

**No synthetic files have been uploaded to the shared Supabase project, n8n, GitHub or any LLM API.** These local fixtures can be transferred only into the authorised isolated trial environment after D0 provisioning. BNM BCM source PDF supplied by owner is a reference; verify version and redistribution/processing permission before external use. MCIPD is marked SULIT and must not be used for public trials.

## 4. Dates and delivery gates

These are **targets, not delivery promises**.

| Target date | Work | Completion evidence |
|---|---|---|
| Fri 4 Dec | Client PowerPoint/PDF, scope and disclosure labels, fictional fixtures | Presentation available and concept slides differentiated from shipped functions |
| Sat–Sun 5–6 Dec | Read-only n8n parity check; choose and provision isolated trial stack; create reviewer role; seed synthetic data | Isolated project/credentials/URL, migration and workflow inventory, access matrix |
| Mon–Tue 7–8 Dec | G4 two-user verification of exposed operations, upload/source integrity and negative security tests | Real browser recordings/screens, RPC/audit rows (no secrets), defects |
| Wed–Thu 9–10 Dec | Fix only critical trial blockers under development rules, rehearse full journey, independent assurance | PASS or PASS WITH CONDITIONS listing explicit restrictions, owner sign-off |
| Fri 11 Dec | Issue individual credentials **only on successful D0 gate**; otherwise guided viewing or self-contained presentation | Login success, revoke/expiry procedure, client support and feedback channel |

## 5. D0 acceptance checklist

| ID | Test | Blocking? |
|---|---|---|
| TRIAL-01 | Isolated project, storage, API secrets, retrieval and logs; no link to development/ReplyFlow records | YES |
| TRIAL-02 | Distinct test accounts: authorised user, roleless user, wrong BU; denied read and mutation responses | YES |
| TRIAL-03 | No Admin exposure; read-only demo permissions unless precisely tested and explicitly authorised | YES |
| TRIAL-04 | Accessed BNM source/version remains clearly marked; inaccurate incomplete extraction **not** shown as fully verified | YES |
| TRIAL-05 | Gap with absent evidence shown as unknown / insufficient, not declared a breach | YES if assessment shown |
| TRIAL-06 | No self-approval; maker-checker and closure protections verified for any exposed write operations | YES if writes exposed |
| TRIAL-07 | No secrets in browser, public GitHub or exports; webhook JWT and operator access verified | YES |
| TRIAL-08 | Screen navigation, role visibility, error and logout flow pass on client's likely browser/device | YES |
| TRIAL-09 | Disclaimers on synthetic data, preview features and limitations visible; owner checks deck | YES |
| TRIAL-10 | Account expiry/revocation, password reset, support and incident response agreed | YES |

## 6. Immediate responsibilities

- **Product owner:** approve isolated trial environment and any costs, use of synthetic test data, client-trial access window and intended externally visible capabilities. No confidential client files or unsanctioned invitations.
- **ChatGPT implementation:** documentation/artifacts prepared; code and infrastructure changes only under owner-authorised scoped delivery and `docs/DEVELOPMENT_RULES.md` quality gates.
- **Claude/independent reviewer:** compare deployed n8n exports, verify actual separate-role journeys/security; flag the difference between a code pass and independent client acceptance.

## 7. Explicit risks, contingency and go/no-go

- Existing Supabase `aegis-ai-test` is single environment hosted in `ap-northeast-1`; not an independently isolated Malaysia-hosted client environment. No client access to it.
- 31 authenticated SECURITY DEFINER RPCs use internal guards; existence of guards and RLS alone does not prove role/BU isolation.
- `REG-02/NOV-030`: stored RMiT rows are short summaries. Do not claim full PD extraction.
- Existing gap engine defaults missing evidence to non-compliant. Do not expose misleading verdicts.
- Reporting is a placeholder; four export types and AI task execution are not yet shown working.
- G4 and deployed n8n parity not passed. Credentials must not be distributed ahead of acceptance.
- **Contingency:** if isolation or G4 fails, give a live guided walk-through or PowerPoint/PDF concept demonstration; postpone independent login rather than weakening controls.

**Current gate at creation: D0 NOT VERIFIED / HOLD.** No client credential, trial environment or live code release created by this document.
