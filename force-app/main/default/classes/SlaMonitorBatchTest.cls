@IsTest
private class SlaMonitorBatchTest {
  /** Inserts requests, then moves the stored deadlines as if time had passed. */
  private static List<Service_Request__c> createAged(
    Integer count,
    Integer minutesToRisk,
    Integer minutesToDue
  ) {
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      count,
      null,
      TestDataFactory.AC
    );
    insert requests;
    for (Service_Request__c request : requests) {
      request.SLA_At_Risk_At__c = System.now().addMinutes(minutesToRisk);
      request.SLA_Due__c = System.now().addMinutes(minutesToDue);
    }
    update requests;
    return requests;
  }

  private static Integer countBySla(
    List<Service_Request__c> requests,
    String status
  ) {
    return [
      SELECT COUNT()
      FROM Service_Request__c
      WHERE Id IN :requests AND SLA_Status__c = :status
    ];
  }

  private static void runMonitor() {
    Test.startTest();
    Database.executeBatch(new SlaMonitorBatch(), SlaMonitorBatch.BATCH_SIZE);
    Test.stopTest();
  }

  @IsTest
  static void marks200RequestsAtRiskOrBreached() {
    List<Service_Request__c> atRisk = createAged(100, -5, 60);
    List<Service_Request__c> breached = createAged(100, -60, -5);
    Assert.areEqual(
      100,
      countBySla(atRisk, RequestConstants.SLA_ON_TRACK),
      'Precondition'
    );

    runMonitor();

    // The escalation flow runs on each of these updates. A flow error would leave them On Track.
    Assert.areEqual(100, countBySla(atRisk, RequestConstants.SLA_AT_RISK));
    Assert.areEqual(100, countBySla(breached, RequestConstants.SLA_BREACHED));
  }

  @IsTest
  static void leavesHealthyAndClosedRequestsAlone() {
    List<Service_Request__c> healthy = createAged(1, 60, 120);
    List<Service_Request__c> cancelled = createAged(1, -60, -5);
    update new Service_Request__c(
      Id = cancelled[0].Id,
      Status__c = RequestConstants.STATUS_CANCELLED
    );

    runMonitor();

    Assert.areEqual(1, countBySla(healthy, RequestConstants.SLA_ON_TRACK));
    Assert.areEqual(1, countBySla(cancelled, RequestConstants.SLA_ON_TRACK));
  }

  @IsTest
  static void schedulerStartsTheBatchAndIsScheduledOnce() {
    Test.startTest();
    Id firstId = SlaMonitorScheduler.start();
    Id secondId = SlaMonitorScheduler.start();
    new SlaMonitorScheduler().execute(null);
    Test.stopTest();

    Assert.areEqual(
      firstId,
      secondId,
      'A second start must not create a second job'
    );
    CronTrigger job = [
      SELECT CronExpression
      FROM CronTrigger
      WHERE Id = :firstId
    ];
    Assert.areEqual(SlaMonitorScheduler.EVERY_HOUR, job.CronExpression);
    Assert.isTrue(
      [
        SELECT COUNT()
        FROM AsyncApexJob
        WHERE ApexClass.Name = 'SlaMonitorBatch' AND JobType = 'BatchApex'
      ] > 0
    );
  }
}
