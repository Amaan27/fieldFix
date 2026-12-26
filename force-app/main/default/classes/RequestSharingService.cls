/**
 * Service Requests are private. This class shares each one with the user of its assigned technician
 * (Apex managed sharing) and removes that access when the job moves to someone else.
 */
public without sharing class RequestSharingService {
  private static final String CAUSE = Schema.Service_Request__Share.RowCause.Assigned_Technician__c;

  public static void grant(List<Service_Request__c> requests) {
    Set<Id> technicianIds = new Set<Id>();
    for (Service_Request__c request : requests) {
      technicianIds.add(request.Assigned_Technician__c);
    }
    technicianIds.remove(null);
    if (technicianIds.isEmpty()) {
      return;
    }
    Map<Id, Technician__c> technicians = new Map<Id, Technician__c>(
      [
        SELECT User__c
        FROM Technician__c
        WHERE Id IN :technicianIds AND User__r.IsActive = TRUE
      ]
    );
    List<Service_Request__Share> shares = new List<Service_Request__Share>();
    for (Service_Request__c request : requests) {
      Technician__c technician = technicians.get(
        request.Assigned_Technician__c
      );
      // The owner already has full access, and Salesforce rejects a second share for them.
      if (technician != null && technician.User__c != request.OwnerId) {
        shares.add(
          new Service_Request__Share(
            ParentId = request.Id,
            UserOrGroupId = technician.User__c,
            AccessLevel = 'Edit',
            RowCause = CAUSE
          )
        );
      }
    }
    // A sharing problem for one user must not block the intake of the request itself.
    for (Database.SaveResult result : Database.insert(shares, false)) {
      if (!result.isSuccess()) {
        System.debug(
          LoggingLevel.ERROR,
          'Request could not be shared: ' + result.getErrors()
        );
      }
    }
  }

  public static void revoke(Set<Id> requestIds) {
    if (!requestIds.isEmpty()) {
      delete [
        SELECT Id
        FROM Service_Request__Share
        WHERE ParentId IN :requestIds AND RowCause = :CAUSE
      ];
    }
  }
}
