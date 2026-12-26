/**
 * Orchestrates everything that happens when a Service Request changes.
 * Fields on the request are set in the before events, so no second update is needed.
 * Related records (workload, history, sharing, notifications, events) are written in the after events.
 *
 * Runs without sharing on purpose: a technician who completes a job must update their own workload
 * counter even though they cannot edit Technician records. User-facing access is enforced in
 * DispatcherBoardController and by permission sets.
 */
public without sharing class ServiceRequestTriggerHandler extends TriggerHandler {
  private static final String DEFAULT_MANUAL_REASON = 'Assigned manually';

  /** Requests whose Assignment Reason was typed for this change, even if the text did not change. */
  private static Set<Id> suppliedReasonIds = new Set<Id>();

  private List<Service_Request__c> newRecords = (List<Service_Request__c>) Trigger.new;
  private List<Service_Request__c> oldRecords = (List<Service_Request__c>) Trigger.old;
  private Map<Id, Service_Request__c> oldById = (Map<Id, Service_Request__c>) Trigger.oldMap;

  public static void markReasonSupplied(Id requestId) {
    suppliedReasonIds.add(requestId);
  }

  protected override void beforeInsert() {
    List<Service_Request__c> toAssign = new List<Service_Request__c>();
    List<Service_Request__c> manual = new List<Service_Request__c>();
    for (Service_Request__c request : newRecords) {
      if (request.Opened_Date__c == null) {
        request.Opened_Date__c = System.now();
      }
      if (request.Assigned_Technician__c != null) {
        manual.add(request);
      } else if (request.Status__c == RequestConstants.STATUS_NEW) {
        toAssign.add(request);
      }
    }
    for (Service_Request__c request : manual) {
      markManual(request, String.isBlank(request.Assignment_Reason__c));
    }
    rejectInactiveTechnicians(manual);
    SlaService.applyDeadlines(newRecords);
    for (Service_Request__c request : newRecords) {
      if (!RequestConstants.isOpen(request)) {
        SlaService.close(request);
      }
    }
    AssignmentEngine.assign(toAssign);
  }

  protected override void beforeUpdate() {
    List<Service_Request__c> manual = new List<Service_Request__c>();
    List<Service_Request__c> deadlineChanged = new List<Service_Request__c>();
    for (Service_Request__c request : newRecords) {
      Service_Request__c old = oldById.get(request.Id);
      if (request.Assigned_Technician__c != old.Assigned_Technician__c) {
        if (request.Assigned_Technician__c == null) {
          clearAssignment(request);
        } else {
          Boolean reasonIsStale =
            request.Assignment_Reason__c == old.Assignment_Reason__c &&
            !suppliedReasonIds.contains(request.Id);
          markManual(request, reasonIsStale);
          manual.add(request);
        }
      }
      Boolean open = RequestConstants.isOpen(request);
      Boolean reopened = open && !RequestConstants.isOpen(old);
      if (
        open &&
        (reopened ||
        request.Priority__c != old.Priority__c ||
        request.Territory__c != old.Territory__c ||
        request.Opened_Date__c != old.Opened_Date__c)
      ) {
        deadlineChanged.add(request);
      }
      if (reopened) {
        request.Closed_Date__c = null;
      } else if (!open && request.Status__c != old.Status__c) {
        SlaService.close(request);
      }
    }
    rejectInactiveTechnicians(manual);
    SlaService.applyDeadlines(deadlineChanged);
  }

  protected override void afterInsert() {
    List<Service_Request__c> assigned = new List<Service_Request__c>();
    Set<Id> unassignedIds = new Set<Id>();
    for (Service_Request__c request : newRecords) {
      if (request.Assigned_Technician__c != null) {
        assigned.add(request);
      } else if (request.Status__c == RequestConstants.STATUS_NEW) {
        unassignedIds.add(request.Id);
      }
    }
    AssignmentHistoryService.log(assigned);
    RequestSharingService.grant(assigned);
    WorkloadService.recalculate(technicianIds(assigned));
    DispatcherNotifier.notifyUnassigned(unassignedIds);
    BoardEventPublisher.publish('Created', newRecords.size());
  }

  protected override void afterUpdate() {
    List<Service_Request__c> reassigned = new List<Service_Request__c>();
    Map<Id, Id> previousTechnicianByRequest = new Map<Id, Id>();
    Set<Id> affectedTechnicians = new Set<Id>();
    Integer visibleChanges = 0;
    for (Service_Request__c request : newRecords) {
      Service_Request__c old = oldById.get(request.Id);
      Boolean technicianChanged =
        request.Assigned_Technician__c != old.Assigned_Technician__c;
      Boolean statusChanged = request.Status__c != old.Status__c;
      if (technicianChanged) {
        previousTechnicianByRequest.put(request.Id, old.Assigned_Technician__c);
        if (request.Assigned_Technician__c != null) {
          reassigned.add(request);
        }
      }
      if (technicianChanged || statusChanged) {
        affectedTechnicians.add(request.Assigned_Technician__c);
        affectedTechnicians.add(old.Assigned_Technician__c);
      }
      if (
        technicianChanged ||
        statusChanged ||
        request.SLA_Status__c != old.SLA_Status__c ||
        request.SLA_Due__c != old.SLA_Due__c ||
        request.Priority__c != old.Priority__c ||
        request.Territory__c != old.Territory__c ||
        request.Category__c != old.Category__c
      ) {
        visibleChanges++;
      }
    }
    RequestSharingService.revoke(previousTechnicianByRequest.keySet());
    RequestSharingService.grant(reassigned);
    AssignmentHistoryService.log(reassigned);
    WorkloadService.recalculate(affectedTechnicians);
    BoardEventPublisher.publish('Updated', visibleChanges);
  }

  protected override void afterDelete() {
    WorkloadService.recalculate(technicianIds(oldRecords));
    BoardEventPublisher.publish('Deleted', oldRecords.size());
  }

  protected override void afterUndelete() {
    RequestSharingService.grant(newRecords);
    WorkloadService.recalculate(technicianIds(newRecords));
    BoardEventPublisher.publish('Restored', newRecords.size());
  }

  private static void markManual(
    Service_Request__c request,
    Boolean useDefaultReason
  ) {
    request.Assignment_Method__c = RequestConstants.METHOD_MANUAL;
    if (useDefaultReason || String.isBlank(request.Assignment_Reason__c)) {
      request.Assignment_Reason__c = DEFAULT_MANUAL_REASON;
    }
    if (request.Status__c == RequestConstants.STATUS_NEW) {
      request.Status__c = RequestConstants.STATUS_ASSIGNED;
    }
  }

  private static void clearAssignment(Service_Request__c request) {
    request.Assignment_Method__c = null;
    request.Assignment_Reason__c = 'Technician removed';
    if (RequestConstants.WORKLOAD_STATUSES.contains(request.Status__c)) {
      request.Status__c = RequestConstants.STATUS_NEW;
    }
  }

  private static void rejectInactiveTechnicians(
    List<Service_Request__c> requests
  ) {
    if (requests.isEmpty()) {
      return;
    }
    Set<Id> ids = technicianIds(requests);
    Map<Id, Technician__c> active = new Map<Id, Technician__c>(
      [SELECT Id FROM Technician__c WHERE Id IN :ids AND Active__c = TRUE]
    );
    for (Service_Request__c request : requests) {
      if (!active.containsKey(request.Assigned_Technician__c)) {
        request.Assigned_Technician__c.addError(
          'This technician is inactive. Choose an active technician.'
        );
      }
    }
  }

  private static Set<Id> technicianIds(List<Service_Request__c> requests) {
    Set<Id> ids = new Set<Id>();
    for (Service_Request__c request : requests) {
      ids.add(request.Assigned_Technician__c);
    }
    ids.remove(null);
    return ids;
  }
}
