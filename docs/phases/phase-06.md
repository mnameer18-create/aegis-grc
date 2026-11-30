# Noventra Phase 6 — Reminder, Due Date & Escalation Engine

Phase 6 evaluates remediation due dates each day, generates deduplicated reminders, dispatches in-app notifications and escalates overdue actions through the Business Unit, Compliance and management hierarchy.

## Components

- `sql/008_reminder_escalation_engine.sql` — rule seeding, evaluation, dispatch, repeat limits, monitoring view and immutable delivery events.
- `n8n/Noventra_Reminder_Escalation_Engine_v1.json` — daily 9:00 AM Malaysia schedule plus a protected manual cycle endpoint.
- `reminder-escalation.html` — interactive monitoring queue, escalation rules and audit activity.

## Engine behavior

- Seven-day upcoming reminder and due-today notice to the action owner.
- Overdue escalation to the Business Unit at Level 1, Compliance at Level 2 and management at Level 3.
- Daily overdue repeats are capped at five and deduplicated by action, rule and evaluation date.
- One-time escalation thresholds remain deduplicated across later engine runs.
- Every queue and successful dispatch operation writes an audit event and delivery event.
- Phase 6 initially delivers through the in-app channel; the same queue contract supports future email and webhook adapters.

## Deployment order

1. Apply migration `008_reminder_escalation_engine.sql` in Supabase.
2. Import the n8n workflow and assign the existing protected webhook and Supabase server credentials.
3. Seed and run the controlled cycle, then run the following-day repeat cycle.
4. Verify queue, dispatch and audit counts before publishing the workflow.

## Controlled test result

Completed on 29 November 2026 using four controlled remediation actions.

- First cycle: 9 generated, 9 sent, 0 failed
- Following-day cycle: 4 generated, 4 sent, 0 failed
- Coverage: upcoming due, due today, overdue, repeated overdue, Business Unit, Compliance and management escalation
- Total reminders sent: 13
- Delivery events: 39 (queued, dispatch started and sent)
- Immutable audit events: 26 (reminder queued and reminder sent)
- Published workflow: daily at 9:00 AM Asia/Kuala_Lumpur plus protected manual cycle
