@IsTest
private class AssignmentEngineTest {
  private static Territory__c north;
  private static Skill__c ac;

  private static void setUp() {
    north = TestDataFactory.createTerritory('North');
    ac = TestDataFactory.createSkill(TestDataFactory.AC);
  }

  @IsTest
  static void assignsMatchingTechnicianInTerritory() {
    setUp();
    Territory__c south = TestDataFactory.createTerritory('South');
    TestDataFactory.createTechnician(south.Id, ac.Id, 3, 5);
    Technician__c local = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      1,
      5
    );

    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    Assert.areEqual(
      local.Id,
      request.Assigned_Technician__c,
      'Territory must win over a higher skill level elsewhere'
    );
    Assert.areEqual(RequestConstants.STATUS_ASSIGNED, request.Status__c);
    Assert.areEqual(RequestConstants.METHOD_AUTO, request.Assignment_Method__c);
    Assert.areEqual(
      'Territory and skill match, level 1, open jobs 1 of 5',
      request.Assignment_Reason__c
    );
  }

  @IsTest
  static void lowestWorkloadWinsBeforeSkillLevel() {
    setUp();
    Technician__c expert = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      3,
      5
    );
    TestDataFactory.createRequest(north.Id, TestDataFactory.AC);
    Assert.areEqual(1, TestDataFactory.openJobs(expert.Id));
    Technician__c beginner = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      1,
      5
    );

    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    Assert.areEqual(
      beginner.Id,
      request.Assigned_Technician__c,
      'The idle technician must win over the busy expert'
    );
  }

  @IsTest
  static void highestSkillLevelBreaksTies() {
    setUp();
    TestDataFactory.createTechnician(north.Id, ac.Id, 1, 5);
    Technician__c expert = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      3,
      5
    );
    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 5);

    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    Assert.areEqual(expert.Id, request.Assigned_Technician__c);
  }

  @IsTest
  static void bestOfSeveralSkillsInCategoryCounts() {
    setUp();
    Technician__c twoSkills = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      1,
      5
    );
    Skill__c advanced = new Skill__c(
      Name = 'Central AC',
      Category__c = TestDataFactory.AC
    );
    insert advanced;
    insert new Technician_Skill__c(
      Technician__c = twoSkills.Id,
      Skill__c = advanced.Id,
      Level__c = 3
    );
    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 5);

    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    Assert.areEqual(twoSkills.Id, request.Assigned_Technician__c);
  }

  @IsTest
  static void bulk200SpreadsWorkEvenly() {
    setUp();
    List<Technician__c> technicians = TestDataFactory.createTechnicians(
      10,
      north.Id,
      ac.Id,
      2,
      25
    );
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      200,
      north.Id,
      TestDataFactory.AC
    );

    Test.startTest();
    insert requests;
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();

    for (Technician__c technician : [
      SELECT Current_Open_Jobs__c, (SELECT Id FROM Service_Requests__r)
      FROM Technician__c
      WHERE Id IN :technicians
    ]) {
      Assert.areEqual(
        20,
        technician.Service_Requests__r.size(),
        '200 requests over 10 equal technicians'
      );
      Assert.areEqual(20, technician.Current_Open_Jobs__c);
    }
    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Assignment_History__c WHERE Method__c = 'Auto']
    );
    Assert.isTrue(
      queriesUsed < 20,
      'Query count must not grow with the number of requests. Used: ' +
      queriesUsed
    );
  }

  @IsTest
  static void bulk200NeverExceedsCapacity() {
    setUp();
    List<Technician__c> technicians = TestDataFactory.createTechnicians(
      3,
      north.Id,
      ac.Id,
      2,
      10
    );

    insert TestDataFactory.buildRequests(200, north.Id, TestDataFactory.AC);

    for (Technician__c technician : [
      SELECT Current_Open_Jobs__c
      FROM Technician__c
      WHERE Id IN :technicians
    ]) {
      Assert.areEqual(10, technician.Current_Open_Jobs__c);
    }
    Assert.areEqual(
      170,
      [
        SELECT COUNT()
        FROM Service_Request__c
        WHERE
          Status__c = 'New'
          AND Assigned_Technician__c = NULL
          AND Assignment_Reason__c = :AssignmentEngine.NO_CAPACITY
      ]
    );
  }

  @IsTest
  static void urgentRequestsGetScarceCapacityFirst() {
    setUp();
    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 1);
    List<Service_Request__c> requests = TestDataFactory.buildRequests(
      3,
      north.Id,
      TestDataFactory.AC
    );
    requests[0].Priority__c = RequestConstants.PRIORITY_LOW;
    requests[2].Priority__c = RequestConstants.PRIORITY_HIGH;

    insert requests;

    Assert.isNull(
      TestDataFactory.reload(requests[0].Id).Assigned_Technician__c
    );
    Assert.isNull(
      TestDataFactory.reload(requests[1].Id).Assigned_Technician__c
    );
    Assert.isNotNull(
      TestDataFactory.reload(requests[2].Id).Assigned_Technician__c
    );
  }

  @IsTest
  static void explainsWhyNobodyMatched() {
    setUp();
    Assert.areEqual(
      AssignmentEngine.NO_TERRITORY,
      TestDataFactory.createRequest(null, TestDataFactory.AC)
        .Assignment_Reason__c
    );
    Assert.areEqual(
      AssignmentEngine.NO_TECHNICIAN,
      TestDataFactory.createRequest(north.Id, TestDataFactory.AC)
        .Assignment_Reason__c
    );

    TestDataFactory.createTechnician(north.Id, ac.Id, 2, 0);
    Assert.areEqual(
      AssignmentEngine.NO_SKILL,
      TestDataFactory.createRequest(north.Id, TestDataFactory.ELECTRICAL)
        .Assignment_Reason__c
    );

    Service_Request__c full = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Assert.areEqual(AssignmentEngine.NO_CAPACITY, full.Assignment_Reason__c);
    Assert.areEqual(RequestConstants.STATUS_NEW, full.Status__c);
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Assignment_History__c],
      'No assignment, no history'
    );
  }

  @IsTest
  static void ignoresInactiveTechniciansAndUsers() {
    setUp();
    Technician__c inactive = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      3,
      5
    );
    inactive.Active__c = false;
    update inactive;
    User leaver = TestDataFactory.createUser('FieldFix_Technician');
    System.runAs(new User(Id = UserInfo.getUserId())) {
      update new User(Id = leaver.Id, IsActive = false);
    }
    Technician__c withoutLogin = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      3,
      5
    );
    withoutLogin.User__c = leaver.Id;
    update withoutLogin;

    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );

    Assert.isNull(request.Assigned_Technician__c);
    Assert.areEqual(
      AssignmentEngine.NO_TECHNICIAN,
      request.Assignment_Reason__c
    );
  }

  @IsTest
  static void leavesPresetTechnicianAlone() {
    setUp();
    TestDataFactory.createTechnician(north.Id, ac.Id, 3, 5);
    Technician__c chosen = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      1,
      5
    );
    Service_Request__c request = TestDataFactory.buildRequests(
      1,
      north.Id,
      TestDataFactory.AC
    )[0];
    request.Assigned_Technician__c = chosen.Id;

    insert request;

    request = TestDataFactory.reload(request.Id);
    Assert.areEqual(chosen.Id, request.Assigned_Technician__c);
    Assert.areEqual(RequestConstants.STATUS_ASSIGNED, request.Status__c);
    Assert.areEqual(
      RequestConstants.METHOD_MANUAL,
      request.Assignment_Method__c
    );
  }
}
