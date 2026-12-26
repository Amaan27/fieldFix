/**
 * Keeps Technician.Current_Open_Jobs__c correct. Recounts from the requests rather than adding or
 * subtracting one, so any earlier error corrects itself.
 */
public without sharing class WorkloadService {
  public static void recalculate(Set<Id> technicianIds) {
    Set<Id> ids = new Set<Id>(technicianIds);
    ids.remove(null);
    if (ids.isEmpty()) {
      return;
    }
    // Lock first, then count: a parallel transaction cannot change the count in between.
    List<Technician__c> technicians = [
      SELECT Id, Current_Open_Jobs__c
      FROM Technician__c
      WHERE Id IN :ids
      FOR UPDATE
    ];
    Map<Id, Integer> openJobs = new Map<Id, Integer>();
    for (AggregateResult row : [
      SELECT Assigned_Technician__c technicianId, COUNT(Id) jobs
      FROM Service_Request__c
      WHERE
        Assigned_Technician__c IN :ids
        AND Status__c IN :RequestConstants.WORKLOAD_STATUSES
      GROUP BY Assigned_Technician__c
    ]) {
      openJobs.put((Id) row.get('technicianId'), (Integer) row.get('jobs'));
    }
    List<Technician__c> changed = new List<Technician__c>();
    for (Technician__c technician : technicians) {
      Integer jobs = openJobs.containsKey(technician.Id)
        ? openJobs.get(technician.Id)
        : 0;
      if (technician.Current_Open_Jobs__c != jobs) {
        technician.Current_Open_Jobs__c = jobs;
        changed.add(technician);
      }
    }
    update changed;
  }
}
