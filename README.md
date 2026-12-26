# FieldFix

Service request intake, automatic technician dispatch and SLA tracking on Salesforce. Built from [SPEC.md](SPEC.md).

- **Intake**: a screen flow creates the request and shows straight away who got the job.
- **Auto-assignment**: territory, skill, capacity, lowest workload, then skill level. Safe for 200 requests at once.
- **SLA tracking**: deadlines in business hours, an hourly monitor, and escalation to service managers.
- **Dispatcher board**: Lightning web components with live updates and manual reassignment.

## Architecture

```mermaid
flowchart TD
    intake["Screen flow: FieldFix_Request_Intake"] --> sr[("Service_Request__c")]
    board["LWC: dispatcherBoard"] --> ctrl["DispatcherBoardController"] --> sr
    sr --> trg["ServiceRequestTrigger and handler"]
    trg -->|before save| engine["AssignmentEngine"]
    trg -->|before save| sla["SlaService"]
    cmdt[("SLA_Config__mdt")] --> sla
    trg -->|after save| work["WorkloadService"] --> tech[("Technician__c")]
    trg -->|after save| hist["AssignmentHistoryService"] --> ah[("Assignment_History__c")]
    trg -->|after save| share["RequestSharingService"]
    trg -->|no match| notif["DispatcherNotifier (Queueable)"] --> disp(["Dispatchers group"])
    trg -->|after commit| evt["Dispatch_Board_Event__e"] -->|empApi| board
    sched["SlaMonitorScheduler, hourly"] --> batch["SlaMonitorBatch"] --> sr
    sr -->|At Risk or Breached| esc["Flow: FieldFix_SLA_Escalation"] --> mgr(["Service Managers group"])
```

## Set up a scratch org

Needs the Salesforce CLI, Node.js and a Dev Hub. Run from the project folder in PowerShell.

```powershell
npm install
sf org create scratch -f config/project-scratch-def.json -a fieldfix -d -y 30
sf api request rest /services/data/v65.0/sobjects/BusinessHours -X POST -b "@scripts/business-hours.json" -o fieldfix
sf project deploy start -d force-app -o fieldfix
sf org assign permset -n FieldFix_Admin -o fieldfix
sf apex run -f scripts/apex/setup.apex -o fieldfix
sf apex run -f scripts/apex/sample-data.apex -o fieldfix
sf org open -o fieldfix -p /lightning/n/Dispatcher_Board
```

`business-hours.json` creates "FieldFix Weekdays" (Monday to Friday, 09:00 to 18:00, Asia/Kolkata). Edit it for other hours.
`setup.apex` adds you to both notification groups and schedules the SLA monitor.

In an org that is not a scratch org, run `scripts/apex/stop-monitor.apex` before redeploying Apex and `setup.apex` after it.
Salesforce blocks Apex deployments while a scheduled job uses the classes.

## Give people access

| Role | Permission set | Public group |
| --- | --- | --- |
| Dispatcher | FieldFix Dispatcher | FieldFix Dispatchers |
| Technician | FieldFix Technician, and set **User** on their Technician record | none |
| Service manager | FieldFix Service Manager | FieldFix Service Managers |
| Administrator | FieldFix Admin | none |

The permission set gives access. The group decides who is notified.

## Test

```powershell
sf apex run test -o fieldfix -l RunLocalTests -c -r human -w 10
npm test
npm run lint
```

## Folders

| Path | Content |
| --- | --- |
| `force-app/main/default` | All metadata: objects, Apex, LWC, flows, permission sets |
| `force-app/test/jest-mocks` | Jest stand-in for `lightning/modal` |
| `scripts` | Setup, sample data and business hours |
| `config` | Scratch org definition |
| `docs` | Full technical documentation |

## Not built

From the stretch list only Platform Events is built. Geocoding, the Agentforce action, reports and dashboards, and the
technician mobile component are open.
