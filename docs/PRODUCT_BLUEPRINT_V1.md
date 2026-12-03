# Noventra Compliance — Product Blueprint v1.0

**Decision baseline:** 3 December 2026 · All eight product areas agreed by the Product Owner in the design conversation.  
**Status:** Product requirements locked; documentation recorded for reconciliation. Not a software release, independent assurance pass, or authorisation to resume development.  
**Scope:** Compliance is the first Noventra GRC product. Future risk, BCM, information security and audit modules are not part of this release unless separately approved.

## 1. Product vision and governance

Noventra is an AI-first compliance operating platform, not a record-keeping application with a chatbot attached. Users upload or select documents, navigate, handle exceptions, exercise judgement and approve consequential decisions. AI performs routine extraction, analysis, drafting and evidence-supported recommendations. The system must connect obligations, internal documents, assessments, findings, actions, tests and reports so users never need GitHub, Supabase or n8n to perform ordinary work.

The eight agreed areas below are the functional baseline. Requirement IDs and measurable tests formalise the agreed direction; detailed implementation choices and unresolved commercial parameters remain subject to reconciliation. The product owner controls scope and business acceptance; ChatGPT owns product design and implementation; Claude independently checks functionality, security and adherence to this blueprint. Follow [Development Rules](DEVELOPMENT_RULES.md), retain [Build Tracker](BUILD_TRACKER.md) and [Assurance](ASSURANCE.md) as evidence, not substitutes for acceptance. Work on main as directed by the owner; do not release unverified runtime changes. No new coding during reconciliation. No scope expansion without owner approval; put new ideas in a future backlog.

## 2. Premium Presentation (UX)

| ID | Requirement | Acceptance |
|---|---|---|
| UX-01 | Premium Apple-inspired frosted glass, natural gradients, clean typography, whitespace, light/dark appearance, floating navigation, subtle purposeful motion. No artificial neon, holographic decoration or spaceship styling. | Review representative desktop/mobile screens with owner; text and status remain readable in both themes and reduced-motion settings. |
| UX-02 | Data View, Card View and Intelligence View across Dashboard, Regulatory Library, Gap Assessment, Findings/Remediation, CET and Reporting. One shared underlying dataset, filters, permissions and business logic; save preferred view. | Switch between views on the same records; totals, selection and authorisation remain consistent; reload retains preference. |
| UX-03 | Intelligence View is an organic interactive relationship map, not a separate module. Document titles, sections, clause numbers/titles, BUs, findings, controls and evidence are meaningful nodes with progressive drill-down, zoom and navigation. | Open a document, expand section and clause, inspect exact text and linked records; connections are backed by actual data or explicitly labelled AI suggestions. No decorative fake data. |
| UX-04 | In-app sheets and contextual help rather than browser prompts; clear pending/error/empty states. | Cancel causes no mutation, duplicate submission prevented, refusal visible, failed processing recoverable; no technical tools necessary. |

## 3. Regulatory Library (REG)

| ID | Requirement | Acceptance |
|---|---|---|
| REG-01 | Manual BNM PD upload initially. Automatically derive document metadata, version, publication/effective dates where present; retain authoritative PDF, version history and traceability. | Upload a real complete PD through Noventra; metadata and original version can be inspected and corrected where needed; duplicate/version handling is explicit. |
| REG-02 | Extract all clauses/subclauses verbatim, including definitions, unnumbered content, tables, appendices and cross-references; retain numbering, hierarchy, page/section references and original S/G markings. Do not replace source text with summaries. | Compare extraction with the complete source across all pages; no silently missing/truncated sections or invented wording/markers; discrepancies surfaced, not silently rewritten. |
| REG-03 | Separate AI overview, themes, flash-card style summaries, and full detailed clause browsing without opening PDF. Search/filter by document, version, classification, theme, applicability and review status. | Open overview and exact clause details; summaries clearly distinguishable from authoritative text; source accessible on demand. |
| REG-04 | Automated extraction completeness and confidence checks; exception-based and batch human review rather than mandatory repetitive manual entry. Audited correction of classification/applicability and uncertain extraction. | Deliberately introduce extraction uncertainty; flag for review, preserve original source, record correction and reviewer. No false claim of verified completeness. |
| REG-05 | Suggest impacted BUs using configured BU functions and clause meaning, with multiple BUs per clause; Compliance may amend. Index approved/eligible source for grounded Intelligence. | Map clauses against a sample organisation, show rationale and allow correction; retrieval returns correct source/version with citations. |
| REG-06 | Automatic external BNM monitoring/notifications not required for initial scope; consider only if straightforward or client requests and owner approves. | Manual upload journey works independently of any BNM API. |

## 4. AI Gap Assessment (GAP)

| ID | Requirement | Acceptance |
|---|---|---|
| GAP-01 | Start from selected PD/version or scoped clauses; upload or reuse multiple internal policies, SOPs, OSOPMs and process documents in one assessment. Retain document versions. | Compare one PD against at least two internal documents without re-uploading previously stored evidence; scope/version displayed. |
| GAP-02 | AI maps each clause to relevant internal passages across selected documents; display exact regulatory and internal wording side-by-side with source document, version, page/section, AI reasoning and recommendations. | Trace selected findings back to each source; multi-document evidence visible; every in-scope clause accounted for. |
| GAP-03 | Distinguish compliant, partially compliant, non-compliant, not applicable, and insufficient evidence/not assessed. Determine applicability; distinguish mandatory S from recommended G and policy design from operational effectiveness. | Missing evidence never silently becomes proven noncompliance; guidance not automatically treated as mandatory breach; ambiguous applicability surfaced. |
| GAP-04 | Visual assessment summary and filters with denominators and unassessed coverage disclosed; AI draft outcomes separate from human decisions. Support batch confirmation where appropriate, exception review, rationale for overrides and authorised final approval. | Change an AI verdict with rationale; original AI result immutable; reviewer, timestamps and audit retained; pending findings cannot masquerade as final approval. |
| GAP-05 | AI prepares draft findings from gaps, can consolidate related weaknesses, and preserves every linked clause and assessment. | Review suggested groups, accept/amend/split/discard drafts; approved findings maintain traceability without duplicate actions. |

## 5. Findings & Remediation (REM) — Option C

| ID | Requirement | Acceptance |
|---|---|---|
| REM-01 | AI drafts finding title, description, evidence, regulatory links, severity, suggested BU/owner, corrective actions and target dates; Compliance reviews, consolidates and authorises release. | Release a confirmed finding linked to multiple gaps; no action issued before required human approval. |
| REM-02 | Flexible management action plan: Compliance prescribes plan/date or BU proposes its own for approval. Support milestones, owner, target date, progress and status. | Complete both routes; BU sees only authorised records; history retains submitted and approved plans. |
| REM-03 | BU uploads implementation evidence; AI assesses sufficiency against finding and clauses, identifies missing support and recommends next action. | Test sufficient and insufficient evidence; source and reasoning visible; reviewer can accept/return with rationale. |
| REM-04 | Due-date extensions with justification, later date, AI exposure analysis, authorised approve/reject and audit; internal reminders/escalation. | Request/approve by distinct authorised actors, reject with rationale, verify effective date and reminder updates. |
| REM-05 | Independent human closure verification; no automatic AI closure. Unified finding workspace: overview, plan, evidence, history, linked clauses/assessments. | Close only after required approvals/evidence; self-review blocked; audit record and links survive reload. |

## 6. Control Effectiveness Testing (CET) — Option C

| ID | Requirement | Acceptance |
|---|---|---|
| CET-01 | Create testing programme from PD, clause, BU or control scope directly in app. AI-generated or manual test procedures; editable, reusable templates; scheduled and ad hoc tests. | Create and launch one AI-generated and one manual/reused programme; confirm scope, control objective, methodology, frequency and sample requirements. |
| CET-02 | Collect Compliance/BU operational evidence and actual test results; AI analyses evidence against test criteria, citations and approved controls. | Demonstrate pass/fail and missing-evidence cases; no rating without supporting evidence or clear uncertainty. |
| CET-03 | Effective, partially effective, ineffective, not applicable and not tested distinctions. AI recommendation plus independent human review/override; final authorised completion. | Tester cannot independently approve own test; rejected result returned; complete only after required reviews; audit retained. |
| CET-04 | Draft findings for ineffective/partially effective controls as appropriate; link existing remediation instead of duplicating it; generate CET report. | Confirm test weakness, create/associate finding and trace through reporting. Gap assessment measures documented arrangements, CET tests actual operation. |

## 7. Dashboard & Management Reporting (RPT) — Option C

| ID | Requirement | Acceptance |
|---|---|---|
| RPT-01 | Ready-to-use role dashboards; Head of Compliance sees organisation-wide data with drill-down. BU views scoped. Customise widgets, resize, reorder, remove, add and filter; save preferences. | Verify two distinct roles, persisted layout, filters and drill-down against underlying records. |
| RPT-02 | Regulatory coverage, confirmed outcomes, unassessed obligations, findings, overdue work, pending approvals, CET effectiveness, BU exposure and trends. Explain metric denominators and avoid double counting shared clauses/findings. | Reconcile dashboard totals with source records; unassessed not counted as compliant; distinguish draft from confirmed results. |
| RPT-03 | AI executive summaries, priority insights, trends, management recommendations and configurable monthly/quarterly/annual/ad hoc templates. | Generate a report from selected reporting period and sections; figures traceable to data and narrative separates facts from suggestions. |
| RPT-04 | Export PowerPoint, PDF, Excel, Word; human review before formal circulation. | Open each generated format, verify readable layout and matching figures; no unauthorised recipient data or circulation. |

## 8. Platform-wide Noventra Intelligence (AI) — Option C

| ID | Requirement | Acceptance |
|---|---|---|
| AI-01 | Floating, accessible contextual assistant across modules; aware of current record and permitted organisational context; conversational questions and source-grounded answers. | Ask questions in library, gap, finding, CET and dashboard contexts; show citations and safe no-evidence response. |
| AI-02 | Automatically perform low-risk extraction, classification suggestions, mapping, evidence analysis, report drafting and routine processing. Prepare drafts and natural-language task plans; human approval for consequential actions. | Request a gap assessment in natural language; inspect scope/plan, create draft only through authorised execution, no hidden approval or release. |
| AI-03 | Proactive internal insights from authorised records (deadlines, related weaknesses, evidence deficiencies, trends). Not external BNM monitoring by default. | Insights trace to live records, accurately distinguish factual signals from inferred relationships. |
| AI-04 | Never bypass role/tenant scope, independently approve findings/closure, conceal adverse outcomes, overwrite AI proposals or fabricate evidence. Record model output, source/version, human decision and action history as appropriate. | Attempt unauthorised retrieval and mutation; denied. Missing source yields uncertainty, overrides preserved, approvals attributable. |
| AI-05 | Reliable processing, validation, failure visibility and retry without duplicate records; cost/usage and model selection controlled by platform. | Simulate processing failure and retry; state visible, no phantom success or duplicate findings. Detailed service limits determined during reconciliation. |

## 9. Organisation, Roles & Workflows (ORG) — Option C

| ID | Requirement | Acceptance |
|---|---|---|
| ORG-01 | Ready-to-use organisation onboarding, profile, branding, BU hierarchy/function descriptions, users and responsibilities. Client can configure without source-code modification. | Set up sample organisation and BUs in app; AI mapping uses configured descriptions. |
| ORG-02 | Default roles: System Admin, Head of Compliance, Compliance Manager, Compliance Executive, BU Head, BU Maker, Management, Auditor. Configurable module/record/action permissions within mandatory boundaries. Admin does not automatically gain business approval rights. | Positive and negative access tests across roles and BUs; authorised Head of Compliance sees full organisation; audit read-only as configured. Multiple roles per user previously deferred; not assumed mandatory for initial demo. |
| ORG-03 | Ready-to-use workflow and form templates; configurable steps, conditions, backup approvers, routing, versioning, notification/escalation and AI recommendations. Enforce segregation of duties irrespective of configuration. | Change a template and launch real workflow; verify routing, version history, permissions and self-approval rejection. |
| ORG-04 | AI preferences and operating authority, appearance and view preferences; sensitive decisions remain human-governed. | Change preferences without weakening mandatory safeguards. |
| ORG-05 | One product codebase supporting isolated single-organisation pilot and later shared multi-tenant or dedicated deployment. Production hosting Malaysia; tenant isolation includes database, storage, retrieval, workflows, logs and exports. | Pilot cannot access development/test data; commercial tests prove cross-tenant denial, dedicated isolation, actual hosting/data flow documented. |
| ORG-06 | Operational readiness: secure credentials, authenticated APIs, append-only audit, monitoring, backups/restore, recovery and documented support. | Independent functional/security gate and restore/error exercise before live client data. |

## 10. Release boundaries and finish line

These are agreed product release objectives from the design conversation, not estimates or assertions of implementation. The detailed reconciliation must map every requirement to a release/test, identify dependencies, and obtain owner approval for any narrower scope. A demo must not be presented as production-ready.

### Release 01 — Demo-ready (secure client interest)

Deliver premium design and three views, complete PD extraction/browsing, multi-document gap assessment, draft findings/remediation, AI-assisted CET, dashboard, management report generation, integrated Intelligence and working role/approval flows. Use realistic public/synthetic data only. All normal actions through Noventra, no manual database edits, n8n intervention or hidden prepared outcomes to make the demonstration work.

Acceptance journey D01: signed-in Compliance user uploads a real BNM PD; inspect complete extracted clauses and overview, BU suggestions, three views and source provenance. D02: compare multiple internal documents, review AI verdicts/uncertainty, authorise consolidated finding. D03: BU submits plan/evidence/extension as applicable, independent Compliance validates and closes; show audit. D04: create CET, record/test evidence, independently review, complete, link finding. D05: Head of Compliance drills into dashboard, queries contextual AI and generates management report. D06: negative role/access, self-review and error/retry cases. Confirm export formats and view coverage against RPT/UX requirements in reconciliation; any proposed deferral needs explicit owner approval.

### Release 02 — Pilot-ready (first organisation, one-month trial)

All demo capabilities plus isolated client environment, organisation onboarding, configurable roles/forms/workflows, secure confidential document handling, reliable AI and recovery, audit/segregation, internal notifications/escalation, backup/restore and independent assurance. Client users independently complete workflows over one month. No production client data until isolation, data handling, security and applicable hosting requirements verified. Record pilot feedback separately from scope changes.

### Release 03 — Commercial-ready (paying organisations)

All pilot requirements plus shared and dedicated Malaysia production deployments, verified end-to-end tenant isolation, repeatable client provisioning, subscription/onboarding operations, production monitoring/support, performance/scalability and operational/security documentation. Demonstrate repeatable onboarding and operational recovery without client-specific code forks. Hosting provider, pricing, contracts, data residency for external AI subprocessors, service targets and capacity thresholds require explicit later decisions; not invented here.

## 11. Reconciliation and acceptance process

1. Inspect canonical frontend, live Supabase schema/RPCs/permissions/migrations, deployed n8n workflows and their exports, storage/auth, AI retrieval, assurance findings and test evidence.
2. For every requirement ID record release, current implementation references, live evidence, classification (Reuse / Enhance / Correct / Build), blockers/dependencies, acceptance test and owner. Mark inaccessible or untested evidence NOT VERIFIED, not presumed working.
3. Produce prioritised fixed demo backlog and estimated effort only after inspection; seek owner approval before implementation. Maintain separate pilot/commercial backlog; no new features silently added.
4. Verify real user journeys and negative tests with distinct roles. Claude independently checks against the blueprint and Development Rules. Only PASS or explicitly accepted PASS WITH CONDITIONS may release; HOLD/NOT VERIFIED cannot count as finished.
5. Owner accepts the demo against D01–D06 and agreed requirements; stop demo development at acceptance and move to client demonstration. Do not wait for all future GRC modules or commercial enhancements.

## 12. Decision record

- Product Owner agreed all eight blueprint areas in the conversation, including Option C for Findings/Remediation, CET, Dashboard/Reporting, Platform-wide AI and Organisation/Roles/Workflows.
- Premium Presentation and three viewing modes locked; no artificial sci-fi design.
- Manual BNM upload initially; AI performs heavy lifting across the platform; Head of Compliance has organisation-wide visibility.
- Three release objectives agreed as direction. Requirement IDs, test cases and detailed boundaries are specification formalisation, not evidence of finished implementation.
- No changes to application code, live data, migrations or workflows in this documentation task. Existing assurance findings and tracker status remain valid until reconciliation. Independent review of this document is pending.
