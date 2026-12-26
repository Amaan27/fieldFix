/** Queueable that tells the FieldFix Dispatchers group about requests nobody could be assigned to. */
public without sharing class DispatcherNotifier implements Queueable {
  /** Title and body of the last notification sent, for tests. */
  @TestVisible
  private static String lastMessage;

  private final Set<Id> requestIds;

  public DispatcherNotifier(Set<Id> requestIds) {
    this.requestIds = requestIds;
  }

  /** Sends one notification for the whole set, in the background where a queueable slot is free. */
  public static void notifyUnassigned(Set<Id> requestIds) {
    if (requestIds.isEmpty()) {
      return;
    }
    DispatcherNotifier job = new DispatcherNotifier(requestIds);
    if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
      System.enqueueJob(job);
    } else {
      job.execute(null);
    }
  }

  public void execute(QueueableContext context) {
    // Read again: a dispatcher may have assigned some of them already.
    List<Service_Request__c> requests = [
      SELECT Id, Name, Category__c, Priority__c, Assignment_Reason__c
      FROM Service_Request__c
      WHERE
        Id IN :requestIds
        AND Assigned_Technician__c = NULL
        AND Status__c = :RequestConstants.STATUS_NEW
      ORDER BY Name
    ];
    List<Group> groups = [
      SELECT Id
      FROM Group
      WHERE
        DeveloperName = :RequestConstants.DISPATCHER_GROUP
        AND Type = 'Regular'
    ];
    List<CustomNotificationType> types = [
      SELECT Id
      FROM CustomNotificationType
      WHERE DeveloperName = :RequestConstants.DISPATCH_NOTIFICATION
    ];
    if (requests.isEmpty() || groups.isEmpty() || types.isEmpty()) {
      return;
    }
    Messaging.CustomNotification notification = new Messaging.CustomNotification();
    notification.setNotificationTypeId(types[0].Id);
    String title;
    String body;
    if (requests.size() == 1) {
      title = requests[0].Name + ' needs a technician';
      body =
        requests[0].Priority__c +
        ' priority ' +
        requests[0].Category__c +
        '. ' +
        requests[0].Assignment_Reason__c;
      notification.setTargetId(requests[0].Id);
    } else {
      title = requests.size() + ' requests need a technician';
      body =
        'From ' +
        requests[0].Name +
        ' to ' +
        requests[requests.size() - 1].Name +
        '. Open the Dispatcher Board.';
      notification.setTargetPageRef(
        '{"type":"standard__navItemPage","attributes":{"apiName":"Dispatcher_Board"}}'
      );
    }
    notification.setTitle(title);
    notification.setBody(body);
    try {
      notification.send(new Set<String>{ groups[0].Id });
      lastMessage = title + ' | ' + body;
    } catch (Exception e) {
      System.debug(
        LoggingLevel.ERROR,
        'Dispatcher notification failed: ' + e.getMessage()
      );
    }
  }
}
