/** Publishes one platform event per change so open dispatcher boards refresh themselves. */
public without sharing class BoardEventPublisher {
  /** Events published in this transaction, for tests. */
  @TestVisible
  private static List<Dispatch_Board_Event__e> published = new List<Dispatch_Board_Event__e>();

  public static void publish(String changeType, Integer recordCount) {
    if (recordCount == 0) {
      return;
    }
    Dispatch_Board_Event__e event = new Dispatch_Board_Event__e(
      Change_Type__c = changeType,
      Record_Count__c = recordCount
    );
    Database.SaveResult result = EventBus.publish(event);
    if (result.isSuccess()) {
      published.add(event);
    } else {
      System.debug(
        LoggingLevel.ERROR,
        'Board event was not published: ' + result.getErrors()
      );
    }
  }
}
