# SPEC — FieldFix: Service Request & Technician Dispatch

## Problem
A home/office services company (AC repair, electrical, IT support) receives service requests from
customers. Today dispatchers assign technicians manually, SLAs get missed, and nobody knows who is
overloaded. FieldFix automates assignment, tracks SLAs and gives dispatchers a live board.

## Users
- **Dispatcher** — monitors requests, overrides assignments, watches SLA risk
- **Technician** — sees assigned jobs, updates status
- **Service Manager** — gets escalations, sees workload/SLA reports

---

## Data model

| Object | Key fields | Notes |
|---|---|---|
| `Service_Request__c` | Account (lookup), Contact (lookup), Category (picklist), Priority (High/Med/Low), Status (New/Assigned/In Progress/On Hold/Completed/Cancelled), Address fields, Territory (lookup), Assigned Technician (lookup), SLA Due (datetime), SLA Status (On Track/At Risk/Breached), Opened/Closed datetime | Core object |
| `Technician__c` | User (lookup), Territory (lookup), Active (checkbox), Max Open Jobs (number), Current Open Jobs (number), Location lat/long (stretch) | |
| `Skill__c` | Name, Category | e.g. "AC Repair", "Networking" |
| `Technician_Skill__c` | Technician (MD), Skill (MD), Level (1–3) | Junction |
| `Territory__c` | Name, Business Hours reference | |
| `Assignment_History__c` | Service Request (MD), Technician, Assigned At, Method (Auto/Manual), Reason | Audit trail |
| `SLA_Config__mdt` | Priority, Hours to Resolve, At-Risk Threshold % | Custom Metadata — no hardcoding |

---

## MVP (must ship)

1. **Request intake** — screen flow (or LWC) to create a request.
2. **Auto-assignment engine (Apex, trigger-driven)** — on insert of a New request, pick the best
   technician: same territory → has required skill → under Max Open Jobs → lowest current workload
   → highest skill level as tie-breaker. Must handle 200 requests in one transaction without
   overloading one technician. If no match → stays unassigned and dispatcher is notified.
3. **Workload tracking** — Current Open Jobs on Technician stays correct on assign, reassign,
   complete, cancel, delete/undelete.
4. **SLA calculation** — SLA Due computed from priority + territory Business Hours (`BusinessHours` class).
5. **SLA monitor (Schedulable + Batch)** — every hour, mark requests At Risk / Breached.
6. **Escalation (Flow)** — record-triggered flow notifies Service Manager when SLA becomes At Risk.
7. **Dispatcher board (LWC)** — parent/child components: unassigned/at-risk request list,
   technician panel with workload, manual reassign action (Apex), toast + error handling.
8. **Assignment history** — every assignment logged.
9. **Tests** — test data factory, bulk tests (200 records), negative cases, real assertions, 90%+.

## Stretch (only after MVP is done)

- **Platform Events + empApi** — technician status updates push live to the dispatcher board.
- **Geocoding callout** — Named Credential + Queueable callout to geocode address, use distance in
  assignment scoring. Mock with `HttpCalloutMock` in tests.
- **Agentforce action** — invocable Apex action so an agent can answer "What's the status of my
  request?" or "Which technicians are free in Territory X?" (only if your dev org supports Agentforce).
- **Reports/dashboard** — SLA compliance, workload by technician.
- **Technician mobile-friendly LWC.**

## Out of scope
Inventory/parts, invoicing, customer portal, real route optimisation.

---

## Skill coverage checklist
- [ ] Trigger + handler pattern (one trigger per object)
- [ ] Bulkified service class with Maps/Sets
- [ ] Custom Metadata for config
- [ ] BusinessHours / datetime logic
- [ ] Schedulable + Batch Apex
- [ ] Queueable (+ callout in stretch)
- [ ] Record-triggered + screen Flow
- [ ] LWC: parent/child, @wire, imperative Apex, events, toasts
- [ ] Platform Events (stretch)
- [ ] Named Credential + HTTP callout + mock (stretch)
- [ ] Security: with sharing, USER_MODE, permission sets
- [ ] Test factory, bulk + negative tests
- [ ] SFDX, scratch org, Git, README with architecture diagram

---

## Plan (~8 weeks, ~8–10 hrs/week)

| Week | Focus |
|---|---|
| 1 (Dec 8) | SFDX project, Git repo, scratch org, data model + permission sets, sample data script |
| 2 | Trigger framework + workload tracking (Current Open Jobs) + tests |
| 3 | Assignment engine v1 (territory + skill + capacity) + bulk tests |
| 4 | Assignment engine v2 (tie-breaks, no-match handling, history) + SLA calculation |
| 5 | SLA Schedulable/Batch + escalation Flow + intake flow |
| 6 | Dispatcher board LWC (list, technician panel, reassign) |
| 7 | Hardening: security review, test quality, README, architecture diagram → **MVP done** |
| 8 | One stretch item (Platform Events recommended first) |

Buffer: weeks slip. If behind, cut stretch — never cut tests or the README.
