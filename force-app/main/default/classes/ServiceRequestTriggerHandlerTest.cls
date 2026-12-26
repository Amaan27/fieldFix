@IsTest
private class ServiceRequestTriggerHandlerTest {
  private static Territory__c north;
  private static Skill__c ac;

  private static void setUp() {
    north = TestDataFactory.createTerritory('North');
    ac = TestDataFactory.createSkill(TestDataFactory.AC);
  }

  @IsTest
  static void everyAssignmentIsLogged() {
    setUp();
    Technician__c first = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Technician__c second = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );

    update new Service_Request__c(
      Id = request.Id,
      Assigned_Technician__c = second.Id
    );
    update new Service_Request__c(
      Id = request.Id,
      Status__c = RequestConstants.STATUS_IN_PROGRESS
    );

    List<Assignment_History__c> history = [
      SELECT Technician__c, Method__c, Reason__c, Assigned_At__c
      FROM Assignment_History__c
      WHERE Service_Request__c = :request.Id
      ORDER BY Name
    ];
    Assert.areEqual(
      2,
      history.size(),
      'A status change alone is not an assignment'
    );
    Assert.areEqual(first.Id, history[0].Technician__c);
    Assert.areEqual(RequestConstants.METHOD_AUTO, history[0].Method__c);
    Assert.areEqual(second.Id, history[1].Technician__c);
    Assert.areEqual(RequestConstants.METHOD_MANUAL, history[1].Method__c);
    Assert.areEqual(
      'Assigned manually',
      history[1].Reason__c,
      'The old automatic reason must not be reused'
    );
    Assert.isNotNull(history[1].Assigned_At__c);
  }

  @IsTest
  static void removingTheTechnicianReturnsTheRequestToNew() {
    setUp();
    Technician__c technician = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    update new Service_Request__c(
      Id = request.Id,
      Assigned_Technician__c = null
    );

    request = TestDataFactory.reload(request.Id);
    Assert.areEqual(RequestConstants.STATUS_NEW, request.Status__c);
    Assert.isNull(request.Assignment_Method__c);
    Assert.areEqual(0, TestDataFactory.openJobs(technician.Id));
  }

  @IsTest
  static void rejectsInactiveTechnician() {
    setUp();
    Technician__c inactive = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    inactive.Active__c = false;
    update inactive;
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    Database.SaveResult result = Database.update(
      new Service_Request__c(
        Id = request.Id,
        Assigned_Technician__c = inactive.Id
      ),
      false
    );

    Assert.isFalse(result.isSuccess());
    Assert.isTrue(
      result.getErrors()[0].getMessage().contains('inactive'),
      result.getErrors()[0].getMessage()
    );
  }

  @IsTest
  static void validationRulesHold() {
    setUp();
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Database.SaveResult noTechnician = Database.update(
      new Service_Request__c(
        Id = request.Id,
        Status__c = RequestConstants.STATUS_IN_PROGRESS
      ),
      false
    );
    Assert.isFalse(
      noTechnician.isSuccess(),
      'Work cannot start without a technician'
    );

    Database.SaveResult noCategory = Database.insert(
      new Service_Request__c(Territory__c = north.Id),
      false
    );
    Assert.isFalse(noCategory.isSuccess(), 'Category is required');

    Technician__c technician = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    Database.SaveResult level = Database.insert(
      new Technician_Skill__c(
        Technician__c = technician.Id,
        Skill__c = ac.Id,
        Level__c = 4
      ),
      false
    );
    Assert.isFalse(level.isSuccess(), 'Level must be 1 to 3');
  }

  @IsTest
  static void technicianSeesOnlyOwnJobsAndCanUpdateStatus() {
    setUp();
    User person = TestDataFactory.createUser('FieldFix_Technician');
    Technician__c mine = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    mine.User__c = person.Id;
    update mine;
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    TestDataFactory.createRequest(north.Id, TestDataFactory.ELECTRICAL);

    System.runAs(person) {
      List<Service_Request__c> visible = [
        SELECT Id, Is_My_Job__c
        FROM Service_Request__c
        WITH USER_MODE
      ];
      Assert.areEqual(1, visible.size(), 'Only the assigned job is visible');
      Assert.areEqual(request.Id, visible[0].Id);
      Assert.isTrue(visible[0].Is_My_Job__c);
      update as user new Service_Request__c(
        Id = request.Id,
        Status__c = RequestConstants.STATUS_COMPLETED
      );
      try {
        update as user new Service_Request__c(
          Id = request.Id,
          Priority__c = RequestConstants.PRIORITY_LOW
        );
        Assert.fail('A technician must not change the priority');
      } catch (Exception e) {
        Assert.isTrue(e.getMessage().contains('inaccessible'), e.getMessage());
      }
    }
    Assert.areEqual(
      0,
      TestDataFactory.openJobs(mine.Id),
      'Workload updates although the user cannot edit technicians'
    );

    update new Service_Request__c(
      Id = request.Id,
      Status__c = RequestConstants.STATUS_IN_PROGRESS
    );
    Technician__c other = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    update new Service_Request__c(
      Id = request.Id,
      Assigned_Technician__c = other.Id
    );
    System.runAs(person) {
      Assert.areEqual(
        0,
        [SELECT COUNT() FROM Service_Request__c WITH USER_MODE],
        'Access ends when the job moves on'
      );
    }
  }

  @IsTest
  static void undeleteRestoresAccess() {
    setUp();
    User person = TestDataFactory.createUser('FieldFix_Technician');
    Technician__c mine = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      5
    );
    mine.User__c = person.Id;
    update mine;
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    delete request;
    undelete request;

    System.runAs(person) {
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM Service_Request__c WITH USER_MODE]
      );
    }
  }

  @IsTest
  static void unassignedRequestsNotifyDispatchersOnce() {
    setUp();
    Test.startTest();
    insert TestDataFactory.buildRequests(200, north.Id, TestDataFactory.AC);
    Assert.areEqual(
      1,
      Limits.getQueueableJobs(),
      'One notification job for the whole transaction'
    );
    Test.stopTest();
  }

  @IsTest
  static void notificationTextFitsOneOrManyRequests() {
    setUp();
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      3,
      north.Id,
      TestDataFactory.AC
    );
    insert requests;

    new DispatcherNotifier(new Set<Id>{ requests[0].Id }).execute(null);
    Assert.isTrue(
      DispatcherNotifier.lastMessage.contains('needs a technician'),
      DispatcherNotifier.lastMessage
    );
    Assert.isTrue(
      DispatcherNotifier.lastMessage.contains(AssignmentEngine.NO_TECHNICIAN),
      DispatcherNotifier.lastMessage
    );

    new DispatcherNotifier(new Map<Id, Service_Request__c>(requests).keySet())
      .execute(null);
    Assert.isTrue(
      DispatcherNotifier.lastMessage.startsWith('3 requests need a technician'),
      DispatcherNotifier.lastMessage
    );

    DispatcherNotifier.lastMessage = null;
    delete requests;
    new DispatcherNotifier(new Map<Id, Service_Request__c>(requests).keySet())
      .execute(null);
    Assert.isNull(DispatcherNotifier.lastMessage, 'Nothing left to report');
  }

  @IsTest
  static void boardEventsArePublishedForVisibleChanges() {
    setUp();
    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 5);
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    BoardEventPublisher.published.clear();

    update new Service_Request__c(
      Id = request.Id,
      Description__c = 'More detail'
    );
    Assert.areEqual(
      0,
      BoardEventPublisher.published.size(),
      'The board does not show the description'
    );

    update new Service_Request__c(
      Id = request.Id,
      Status__c = RequestConstants.STATUS_IN_PROGRESS
    );
    Assert.areEqual(1, BoardEventPublisher.published.size());
    Assert.areEqual('Updated', BoardEventPublisher.published[0].Change_Type__c);
    Assert.areEqual(1, BoardEventPublisher.published[0].Record_Count__c);
  }

  @IsTest
  static void bypassSwitchesTheHandlerOff() {
    setUp();
    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 5);
    TriggerHandler.bypass('ServiceRequestTriggerHandler');
    Assert.isNull(
      TestDataFactory.createRequest(north.Id, TestDataFactory.AC)
        .Assigned_Technician__c
    );

    TriggerHandler.clearBypass('ServiceRequestTriggerHandler');
    Assert.isNotNull(
      TestDataFactory.createRequest(north.Id, TestDataFactory.AC)
        .Assigned_Technician__c
    );
  }
}
