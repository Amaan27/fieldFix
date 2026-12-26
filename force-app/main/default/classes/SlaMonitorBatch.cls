/**
 * Moves open requests to At Risk or Breached when their time comes. The query uses the stored
 * At Risk From time, so only requests that may need a change are loaded.
 */
public without sharing class SlaMonitorBatch implements Database.Batchable<SObject> {
  public static final Integer BATCH_SIZE = 200;

  public Database.QueryLocator start(Database.BatchableContext context) {
    Datetime now = System.now();
    return Database.getQueryLocator(
      [
        SELECT Id, SLA_Due__c, SLA_At_Risk_At__c, SLA_Status__c
        FROM Service_Request__c
        WHERE
          Status__c IN :RequestConstants.OPEN_STATUSES
          AND SLA_At_Risk_At__c <= :now
          AND SLA_Status__c != :RequestConstants.SLA_BREACHED
      ]
    );
  }

  public void execute(
    Database.BatchableContext context,
    List<Service_Request__c> scope
  ) {
    Datetime now = System.now();
    List<Service_Request__c> changed = new List<Service_Request__c>();
    for (Service_Request__c request : scope) {
      String status = SlaService.statusAt(request, now);
      if (status != request.SLA_Status__c) {
        changed.add(
          new Service_Request__c(Id = request.Id, SLA_Status__c = status)
        );
      }
    }
    // Partial success: one bad record must not stop the others from being escalated.
    for (Database.SaveResult result : Database.update(changed, false)) {
      if (!result.isSuccess()) {
        System.debug(
          LoggingLevel.ERROR,
          'SLA monitor could not update a request: ' + result.getErrors()
        );
      }
    }
  }

  public void finish(Database.BatchableContext context) {
    return;
  }
}
