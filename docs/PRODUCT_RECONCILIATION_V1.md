# Noventra Compliance — Blueprint reconciliation v1 (repository review)

3 December 2026. Status: preliminary reconciliation; live verification and owner approval outstanding. No runtime changes authorised. Reference: [Product Blueprint v1.0](PRODUCT_BLUEPRINT_V1.md), [Assurance](ASSURANCE.md), [Build Tracker](BUILD_TRACKER.md), canonical index.html, n8n exports and Supabase README. Latest independent assurance dated 2 Dec reports H3 PASS, C2–C4 closed, G4 open, migrations through 026, one Supabase environment. Repository read and browser text snapshot of v0.10.2 completed; no authenticated interactive click-through, direct live SQL or n8n execution in this session. Browser snapshot includes a no-role label and dashboard records; this is a verification lead, not proof of access exposure. The snapshot does not establish active user identity. All classifications are implementation recommendations, not passed acceptance tests. No requirement is independently accepted against the new blueprint yet.

## Requirement inventory (39)

Reuse means retain the implementation direction, not a new gate pass. Enhance means extend existing working foundation. Correct means a known discrepancy with requirements. Build means essential capability missing from reviewed canonical path or not demonstrated by existing evidence. All rows retain NOT VERIFIED for new blueprint end-to-end acceptance. Release allocation below is provisional; no silent deferrals.

| ID | Classification | Target acceptance | Evidence / required work |
|---|---|---|---|
| UX-01 | Enhance | D01–D05 | iOS shell exists; owner visual, dark/mobile and motion checks pending |
| UX-02 | Build | D01–D05 | No named three-view switch or persisted view mode in index |
| UX-03 | Build | D01–D05 | No relationship graph workspace in canonical index |
| UX-04 | Enhance | D06 | H3 PASS; G4 click-through open; datePlusOne local/UTC issue; busy/cancel and error recovery verify |
| REG-01 | Enhance | D01 | Secure upload exists; metadata currently manual; verify version and stable source access |
| REG-02 | Correct | D01 | Single AI extraction stage with verbatim prompt, no demonstrated full-page completeness; preserve tables/appendices and real checksums |
| REG-03 | Enhance | D01 | Document-first list and clause filters exist; overview/themes/full version-aware source browsing missing |
| REG-04 | Enhance | D01 D06 | Confidence and audited correction exist; exception/batch and completeness checks needed |
| REG-05 | Build | D01 D05 | BU mapping from organisation functions absent; 37 embeddings recorded, automatic indexing unverified |
| REG-06 | Reuse | D01 | Manual upload route exists; no external BNM monitoring dependency required; new real upload still G4 |
| GAP-01 | Enhance | D02 | One internal_document_id in workflow; multi-document/version scope and reuse in app needed |
| GAP-02 | Enhance | D02 | Side-by-side source view exists; multi-source evidence, quote validation and full scope reconciliation missing |
| GAP-03 | Correct | D02 D06 | Workflow explicitly uses non_compliant for missing evidence and invalid outcome; conditional S/G/applicability absent |
| GAP-04 | Enhance | D02 D06 | AI immutable verdict and review exist; batch review, honest unknowns, complete denominators and canonical override enforcement need checks |
| GAP-05 | Build | D02 | One gap-to-action path exists; consolidated draft findings, split/merge and linked clauses not demonstrated |
| REM-01 | Enhance | D02 D03 | Finding assignment RPC exists; multi-gap draft and approval/release path needed |
| REM-02 | Build | D03 | Action queue/dates/progress exist; both plan routes and milestones/approval history not demonstrated |
| REM-03 | Enhance | D03 | Evidence upload/review exists; AI sufficiency assessment absent from intake route |
| REM-04 | Enhance | D03 D06 | Extension review and scheduled reminder engine exist; AI exposure analysis and G4 date/role test pending |
| REM-05 | Enhance | D03 D06 | Closure RPC and evidence guard exist; unified finding detail, audit/history and independence acceptance pending |
| CET-01 | Build | D04 | Creation and mapping operator n8n-only per assurance; app programme generation/edit/reuse/schedule needed |
| CET-02 | Enhance | D04 | Test recording exists; evidence collection path and AI criteria analysis missing in canonical app |
| CET-03 | Enhance | D04 D06 | Independent review triggers and sheets exist; AI rating/review separate and G4 completion pending |
| CET-04 | Enhance | D04 D05 | Auto-remediation controlled test exists; human draft/link existing finding and report needed |
| RPT-01 | Enhance | D05 | Saved dashboard and widgets exist; role visibility, drill-down, no stale/fallback data need verification |
| RPT-02 | Correct | D05 | Current metrics incomplete; hard-coded fallback and build-status reporting not business reporting; reconcile denominators |
| RPT-03 | Build | D05 | reports() explicitly placeholder; build report templates and source-grounded narratives |
| RPT-04 | Build | D05 | No functional four-format export demonstrated |
| AI-01 | Enhance | D05 D06 | Standalone Intelligence page and grounded query pipeline; contextual floating assistant and automatic indexing needed |
| AI-02 | Build | D02 D04 D05 | Current governed suggestions do not execute operational tasks; implement authorised drafts/plan execution |
| AI-03 | Enhance | D05 | Dashboard priority summary exists; proactive evidence-grounded cross-module feed needed |
| AI-04 | Enhance | D06 | JWT, audit, role controls and gap immutable AI output exist; scope all retrieval/tasks and enforce negative tests |
| AI-05 | Enhance | D06 | Error workflow and idempotent loader recorded; real failure/retry and visible processing state not verified |
| ORG-01 | Build | D01 demo profile; pilot full | BU master/user admin exists; onboarding, hierarchy and BU function profile absent from canonical UI |
| ORG-02 | Enhance | D06 demo; pilot full | Six base roles scoped/tested; Management/Auditor and custom permissions not established |
| ORG-03 | Enhance | D03 D04 D06 demo; pilot full | Builder templates save/publish; actual business route binding and backup/routing enforcement unverified |
| ORG-04 | Build | D05 demo view; pilot full | AI operating preferences and organisation configuration absent |
| ORG-05 | Build | Pilot isolated; commercial shared/dedicated | One ap-northeast-1 environment; tenant model and Malaysia deployment not implemented per assurance |
| ORG-06 | Enhance | D06 baseline; pilot full | Audit/RPC protections and error logging exist; restore, secure operations and A5/A7/A8/A11/A17 open |

Counts: Enhance 23; Build 12; Correct 3; Reuse 1. Counts are scope classifications, not a percentage complete.

## Reference corpus — local fixtures, not committed PDFs

Owner provided these exact six PDFs; inspected with PyMuPDF: 695 physical pages, each has an extractable text layer; this does not prove semantic completeness, correct reading order or table fidelity. No files uploaded to Supabase, n8n, AI APIs or public GitHub. MCIPD body pages carry SULIT marking: restrict handling and confirm permission before external processing or redistribution. Corpus hashes identify exact supplied versions; no assertion they are latest external versions.

| Filename | Issued | PDF pages | SHA-256 |
|---|---|---:|---|
| pd-bcm.pdf | 19 Dec 2022 | 26 | f5f1129f9ad6980a6f6e9d0b8b60f59bfade0b86d297ef279b686e88f78896b5 |
| mcipd_pd_2025.pdf | 31 Oct 2025 | 37 | e453e9f3f24fb3d266fd94f8f37fa70653beeab52305c575924af21ddc8ed6be |
| 27012025_Revised_E-Money_PD_v2(1).pdf | 31 Jan 2025 | 77 | ab74443c48bcca9f5b77043c53a6445da7b17e133432a8551a2567b509997c93 |
| pd-tecreq-psr-mar2026.pdf | 12 Mar 2026 | 76 | ccc454d9a6a73e7504af652f3a30183ff3d11b906ee19812ede65b126189bbfe |
| pd-rmit-sep26.pdf | 25 Sep 2026 | 113 | d7b8e6753a78514e90fbfe0cef6bd40ff8bccbfc60e17c7575db4cec1fba6cd6 |
| pd-orr-jan2026.pdf | 30 Jan 2026 | 366 | afebc632fa1086bcecdd78788808c5d67450abada56f242ee0e981748721f524 |

Test cases:
- BCM: PDF 4 / printed 2, paragraph 4.1 separate effective dates; PDF 13 / printed 11, paragraphs 9.10–9.13 recovery objectives; appendix and figure handling.
- TR PSR: PDF 4–5, paragraphs 2.2/2.4/2.6, tier and RMiT exclusions, effective classification different from original S/G; paragraph 4.1 one year after issuance; 7.1 partial supersession of E-Money paragraphs 27–31. Evaluate as-of date; do not mark future requirements effective prematurely.
- RMiT: PDF 1 and 4 issue/effective date differ; paragraphs 2.2/5.2 applicability and NCII conditions; preserve footnotes, appendices and cross references.
- MCIPD: PDF 3 / printed 1, Part B vs C applicability; PDF 9 / printed 7, paragraph 10.9 guidance on other policies; forms and sensitive markings.
- E-Money: cover and PDF 5 / printed 2 S/G definitions; PDF 15 / printed 12 eligible-EMI conditional requirements; link BCM and technology requirements without conflating versions.
- ORR: PDF 2–4 list of tables and 17 appendices; PDF 13–14 Table 1 multi-page applicability; preserve row/column relationships, thresholds, data fields and footnotes. 366-page stress fixture.
- Create clearly labelled fictional internal BCM Policy, BIA/DR plan and evidence fixtures with deliberate compliant, partial, explicit contradiction, missing evidence and N/A cases; never use actual employer or client confidential information. Validate source text page-by-page and manually adjudicate expected outcomes, not AI grading itself. Use two distinct authorised user sessions for maker-checker. Include retry/idempotency, duplicate uploads, version separation, cross-BU denials and no-evidence tests.

## Dependency-ordered demo work packages (proposed, not approved)

| Package | Deliverable | Acceptance | Indicative focused engineering person-days |
|---|---|---|---|
| W0 | Live baseline, G4 and blueprint evidence inventory; secure demo fixture plan | Reconcile repo/live drift, owner approval, no-role access and existing role tests, isolate synthetic records | 2–4 |
| W1 | Shared premium shell, three reusable presentation primitives, navigation, loading/errors and role-safe state | UX tests on shared live data; extend across modules as built | 4–7 |
| W2 | Complete source ingestion, version/applicability, hierarchy, source verification, automatic indexing and BU suggestions | D01 BCM first; six corpus extraction checks; ORR stress | 8–14 |
| W3 | Multi-document gap engine, evidence validation, unknown/conditional outcome, human review and consolidated drafts | D02, negative evidence tests | 6–10 |
| W4 | Findings/plan/evidence/extension/closure lifecycle, AI assessments and audit | D03 and D06 | 5–9 |
| W5 | CET creation, scope, AI/manual templates, evidence review and linked findings | D04 and D06 | 5–9 |
| W6 | Dashboard metrics, report templates, four formats, three views across completed modules | D05 and UX-02 | 6–11 |
| W7 | Contextual AI assistant and approved draft task execution; proactive insights | D02/D04/D05/D06 | 5–9 |
| W8 | Demo organisation/roles/workflow binding, end-to-end acceptance and Claude gate | D01–D06 complete; owner sign-off | 5–9 |

Indicative total 46–82 focused engineering person-days (not elapsed days, not a promise; ranges overlap conceptually but summed as work packages; re-estimate after W0 and actual extraction benchmarks). Assumes existing foundation reusable and no major refactor; independent assurance, owner review delays and rework may extend calendar. No credible API cost until representative ingestion/gap/CET jobs measure input/output tokens, retries, storage and concurrency. Existing subscriptions are not incremental costs; owner to confirm plans and budget. No provider price claims. Pilot and commercial effort separate; no confidential client data until security and isolation accepted.

## Live handoff / remaining verification

Claude or Work with authorised live access: verify migrations 001–026 and function bodies, actual deployed node exports/credentials by name only, current schema and table permissions; G4 with distinct users; UI access checks including no-role account and state after logout; verify 37 embeddings and ingestion-triggered indexing; test real error alert flow; confirm existing role permission names, original RPC parameters and raw errors. Inspect old v1 gap review path for override bypass, date handling and duplicate submit, fallback/sample metrics, source quote validation and upload metadata. Do not mutate data during reconciliation except separately authorised controlled G4 test records. Record evidence, not secrets. Keep A5/A7/A8/A11/A17 open until independently verified. Reconcile README status drift (Supabase README 021 vs assurance 026; n8n README candidate note vs deployed assurance) in subsequent documentation gate.

No development resumes until W0 live reconciliation and the owner approves fixed demo scope. Product blueprint remains unchanged. No new phase marked complete.
