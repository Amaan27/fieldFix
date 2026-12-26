@IsTest
private class WorkloadServiceTest {
  private static Territory__c north;
  private static Skill__c ac;
  private static Technician__c first;

  private static void setUp() {
    north = TestDataFactory.createTerritory('North');
    ac = TestDataFactory.createSkill(TestDataFactory.AC);
    first = TestDataFactory.createTechnician(north.Id, ac.Id, 2, 300);
  }

  @IsTest
  static void statusChangesMoveTheCounter() {
    setUp();
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Assert.areEqual(1, TestDataFactory.openJobs(first.Id), 'Assigned counts');

    setStatus(request, RequestConstants.STATUS_IN_PROGRESS);
    Assert.areEqual(
      1,
      TestDataFactory.openJobs(first.Id),
      'In Progress counts'
    );
    setStatus(request, RequestConstants.STATUS_ON_HOLD);
    Assert.areEqual(1, TestDataFactory.openJobs(first.Id), 'On Hold counts');
    setStatus(request, RequestConstants.STATUS_COMPLETED);
    Assert.areEqual(
      0,
      TestDataFactory.openJobs(first.Id),
      'Completed frees the slot'
    );
    setStatus(request, RequestConstants.STATUS_IN_PROGRESS);
    Assert.areEqual(
      1,
      TestDataFactory.openJobs(first.Id),
      'Reopened counts again'
    );
    setStatus(request, RequestConstants.STATUS_CANCELLED);
    Assert.areEqual(
      0,
      TestDataFactory.openJobs(first.Id),
      'Cancelled frees the slot'
    );
  }

  @IsTest
  static void reassignMovesTheJob() {
    setUp();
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

    request.Assigned_Technician__c = second.Id;
    update request;

    Assert.areEqual(0, TestDataFactory.openJobs(first.Id));
    Assert.areEqual(1, TestDataFactory.openJobs(second.Id));
  }

  @IsTest
  static void deleteAndUndeleteKeepTheCounterRight() {
    setUp();
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    delete request;
    Assert.areEqual(0, TestDataFactory.openJobs(first.Id));
    undelete request;
    Assert.areEqual(1, TestDataFactory.openJobs(first.Id));
  }

  @IsTest
  static void bulk200CompleteReassignAndDelete() {
    setUp();
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      200,
      north.Id,
      TestDataFactory.AC
    );
    insert requests;
    Assert.areEqual(200, TestDataFactory.openJobs(first.Id));
    Technician__c second = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      2,
      300
    );

    Test.startTest();
    List<Service_Request__c> changes = new List<Service_Request__c>();
    for (Integer i = 0; i < 200; i++) {
      Service_Request__c change = new Service_Request__c(Id = requests[i].Id);
      if (i < 50) {
        change.Status__c = RequestConstants.STATUS_COMPLETED;
      } else {
        change.Assigned_Technician__c = second.Id;
      }
      changes.add(change);
    }
    update changes;
    Assert.areEqual(0, TestDataFactory.openJobs(first.Id));
    Assert.areEqual(150, TestDataFactory.openJobs(second.Id));
    delete changes;
    Test.stopTest();

    Assert.areEqual(0, TestDataFactory.openJobs(second.Id));
  }

  @IsTest
  static void recalculateRepairsAWrongCounter() {
    setUp();
    TestDataFactory.createRequest(north.Id, TestDataFactory.AC);
    first.Current_Open_Jobs__c = 42;
    update first;

    WorkloadService.recalculate(new Set<Id>{ first.Id, null });

    Assert.areEqual(1, TestDataFactory.openJobs(first.Id));
  }

  private static void setStatus(Service_Request__c request, String status) {
    update new Service_Request__c(Id = request.Id, Status__c = status);
  }
}
