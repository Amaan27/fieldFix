@IsTest
private class SlaServiceTest {
  private static final Integer HOUR_MS = 3600000;

  private static Id defaultHours() {
    return [SELECT Id FROM BusinessHours WHERE IsDefault = TRUE].Id;
  }

  /** Reads the target from custom metadata, so tests keep passing when an admin changes it. */
  private static Long allowedMs(String priority) {
    return (SLA_Config__mdt.getInstance(priority).Hours_to_Resolve__c * HOUR_MS)
      .longValue();
  }

  @IsTest
  static void deadlineFollowsPriority() {
    Territory__c north = TestDataFactory.createTerritory('North');
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      3,
      north.Id,
      TestDataFactory.AC
    );
    List<String> priorities = new List<String>{ 'High', 'Medium', 'Low' };
    for (Integer i = 0; i < 3; i++) {
      requests[i].Priority__c = priorities[i];
    }
    insert requests;

    for (Integer i = 0; i < 3; i++) {
      Service_Request__c request = TestDataFactory.reload(requests[i].Id);
      Assert.areEqual(
        BusinessHours.add(
          defaultHours(),
          request.Opened_Date__c,
          allowedMs(priorities[i])
        ),
        request.SLA_Due__c,
        priorities[i]
      );
      Assert.isTrue(
        request.SLA_At_Risk_At__c < request.SLA_Due__c,
        'At risk must come before due'
      );
      Assert.areEqual(RequestConstants.SLA_ON_TRACK, request.SLA_Status__c);
    }
  }

  @IsTest
  static void territoryHoursSkipTheWeekend() {
    List<BusinessHours> weekdays = [
      SELECT Id
      FROM BusinessHours
      WHERE Name = 'FieldFix Weekdays' AND IsActive = TRUE
    ];
    if (weekdays.isEmpty()) {
      // Apex cannot create business hours. The setup guide does, so this only skips in a bare org.
      return;
    }
    Territory__c north = new Territory__c(
      Name = 'North',
      Business_Hours__c = weekdays[0].Id
    );
    insert north;
    Service_Request__c request = TestDataFactory.buildRequests(
      1,
      north.Id,
      TestDataFactory.AC
    )[0];
    request.Priority__c = RequestConstants.PRIORITY_HIGH;
    // Friday 2 January 2026, 17:00 in Kolkata (UTC+5:30). Hours are Monday to Friday, 09:00 to 18:00.
    request.Opened_Date__c = Datetime.newInstanceGmt(2026, 1, 2, 11, 30, 0);
    insert request;

    Integer highHours = SLA_Config__mdt.getInstance('High')
      .Hours_to_Resolve__c.intValue();
    // One hour is used on Friday, the rest runs from Monday 09:00.
    Datetime expected = Datetime.newInstanceGmt(2026, 1, 5, 3, 30, 0)
      .addHours(highHours - 1);
    Assert.areEqual(expected, TestDataFactory.reload(request.Id).SLA_Due__c);
  }

  @IsTest
  static void priorityChangeMovesTheDeadline() {
    Territory__c north = TestDataFactory.createTerritory('North');
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Datetime mediumDue = request.SLA_Due__c;

    request.Priority__c = RequestConstants.PRIORITY_HIGH;
    update request;

    request = TestDataFactory.reload(request.Id);
    Assert.areNotEqual(mediumDue, request.SLA_Due__c);
    Assert.areEqual(
      BusinessHours.add(
        defaultHours(),
        request.Opened_Date__c,
        allowedMs('High')
      ),
      request.SLA_Due__c
    );
  }

  @IsTest
  static void statusDependsOnTheMoment() {
    Datetime now = System.now();
    Service_Request__c request = new Service_Request__c(
      SLA_At_Risk_At__c = now.addHours(1),
      SLA_Due__c = now.addHours(2)
    );

    Assert.areEqual(
      RequestConstants.SLA_ON_TRACK,
      SlaService.statusAt(request, now)
    );
    Assert.areEqual(
      RequestConstants.SLA_AT_RISK,
      SlaService.statusAt(request, now.addHours(1))
    );
    Assert.areEqual(
      RequestConstants.SLA_BREACHED,
      SlaService.statusAt(request, now.addHours(2))
    );
    Assert.isNull(
      SlaService.statusAt(new Service_Request__c(), now),
      'No deadline, no status'
    );
  }

  @IsTest
  static void closingStampsTheResultAndReopeningClearsIt() {
    Territory__c north = TestDataFactory.createTerritory('North');
    Skill__c ac = TestDataFactory.createSkill(TestDataFactory.AC);
    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 5);
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      2,
      north.Id,
      TestDataFactory.AC
    );
    requests[1].Opened_Date__c = System.now().addDays(-60);
    insert requests;
    Assert.areEqual(
      RequestConstants.SLA_BREACHED,
      TestDataFactory.reload(requests[1].Id).SLA_Status__c
    );
    update new Service_Request__c(
      Id = requests[0].Id,
      SLA_Status__c = RequestConstants.SLA_AT_RISK
    );

    for (Service_Request__c request : requests) {
      update new Service_Request__c(
        Id = request.Id,
        Status__c = RequestConstants.STATUS_COMPLETED
      );
    }

    Service_Request__c met = TestDataFactory.reload(requests[0].Id);
    Service_Request__c missed = TestDataFactory.reload(requests[1].Id);
    Assert.isNotNull(met.Closed_Date__c);
    Assert.areEqual(
      RequestConstants.SLA_ON_TRACK,
      met.SLA_Status__c,
      'Finished before the deadline'
    );
    Assert.areEqual(
      RequestConstants.SLA_BREACHED,
      missed.SLA_Status__c,
      'Finished after the deadline'
    );

    update new Service_Request__c(
      Id = missed.Id,
      Status__c = RequestConstants.STATUS_IN_PROGRESS
    );
    missed = TestDataFactory.reload(missed.Id);
    Assert.isNull(missed.Closed_Date__c);
    Assert.areEqual(RequestConstants.SLA_BREACHED, missed.SLA_Status__c);
  }
}
