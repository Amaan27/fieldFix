/** Writes the assignment audit trail. */
public without sharing class AssignmentHistoryService {
  /** Logs one history record per request, using the method and reason stored on the request. */
  public static void log(List<Service_Request__c> requests) {
    List<Assignment_History__c> entries = new List<Assignment_History__c>();
    Datetime now = System.now();
    for (Service_Request__c request : requests) {
      entries.add(
        new Assignment_History__c(
          Service_Request__c = request.Id,
          Technician__c = request.Assigned_Technician__c,
          Assigned_At__c = now,
          Method__c = request.Assignment_Method__c,
          Reason__c = request.Assignment_Reason__c
        )
      );
    }
    insert entries;
  }
}
