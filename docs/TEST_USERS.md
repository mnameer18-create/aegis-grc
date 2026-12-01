# Noventra test users and access (v0.10.0)

Passwords are held by the owner only. They are never stored in this repository or shared in chat.

| Login (email) | Role | Business Unit | Screens | Can do |
|---|---|---|---|---|
| abc+nov-admin@gmail.com | System Administrator | — | Users, Builder, Audit | Assign roles (not their own), edit builder drafts. No compliance data or decisions |
| abc+nov-hoc@gmail.com | Head of Compliance | — | All except Users | Backup approver: clause/gap review, evidence review, extension approval, closure, CET review/completion, approve AI answers, publish builder templates |
| abc+nov-mgr@gmail.com | Compliance Manager | — | All except Users | Same as Head of Compliance (primary approver) |
| abc+nov-exec@gmail.com | Compliance Executive | — | Dashboard, Remediation, Reg Library, Gap, Reminders, CET, Intelligence, Reports | Upload regulatory/internal documents, review clauses and gap findings, review evidence, request extensions, record CET tests, review CET items, ask Intelligence |
| abc+nov-exec2@gmail.com | Compliance Executive | — | As above | As above; use as the second Executive for CET maker-checker |
| abc+nov-hops@gmail.com | Head of Operations | Operations | Remediation, Reg Library, Reminders | View only, Operations items only |
| abc+nov-opsmaker@gmail.com | Operations Maker | Operations | Remediation, Reg Library, Reminders | Upload evidence and request extensions for Operations actions only |
| abc+nov-hcc@gmail.com | Head of Customer Care | Customer Care | Remediation, Reg Library, Reminders | View only, Customer Care items only |
| abc+nov-ccmaker@gmail.com | Customer Care Maker | Customer Care | Remediation, Reg Library, Reminders | Upload evidence and request extensions for Customer Care actions only |

Older accounts (`test@compliance.com`, `phase10.qa…@noventra.test`) have no role and see "No role assigned".

## Rules the database enforces regardless of the app
- Every app function checks the role's permission first (`role_permissions` table, migration 019).
- Business Unit users only receive their own unit's remediation actions and reminders; gap assessments and CET are Compliance-only.
- Maker-checker (migration 018): nobody can approve their own CET test, evidence or extension request.
- Every role change is recorded in `audit_events`.

## Suggested acceptance run (gate G4)
1. **Ops Maker:** upload evidence on an Operations action; request a due-date extension.
2. **Executive:** review (approve) the evidence.
3. **Manager:** approve the extension; verify closure.
4. **Executive:** record a CET test result. **Executive 2:** review it. **Manager:** complete the CET assessment.
5. **Executive:** confirm a clause's applicability and a gap finding.
6. **Head of Operations / Head of Customer Care:** confirm view-only access to their own unit.
7. **Admin:** change a test user's role and confirm the audit entry.
