@IsTest
private class DispatcherBoardControllerTest {
  private static Territory__c north;
  private static Territory__c south;
  private static Skill__c ac;
  private static Technician__c technician;
  private static User dispatcher;

  private static void setUp() {
    dispatcher = TestDataFactory.createUser('FieldFix_Dispatcher');
    north = TestDataFactory.createTerritory('North');
    south = TestDataFactory.createTerritory('South');
    ac = TestDataFactory.createSkill(TestDataFactory.AC);
    technician = TestDataFactory.createTechnician(north.Id, ac.Id, 2, 2);
  }

  private static String assignError(
    Id requestId,
    Id technicianId,
    String reason,
    Boolean allowOver
  ) {
    try {
      DispatcherBoardController.assignTechnician(
        requestId,
        technicianId,
        reason,
        allowOver
      );
    } catch (AuraHandledException e) {
      return e.getMessage();
    }
    return null;
  }

  @IsTest
  static void boardDataMatchesTheRequests() {
    setUp();
    TestDataFactory.createRequest(north.Id, TestDataFactory.AC);
    Service_Request__c late = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    update new Service_Request__c(
      Id = late.Id,
      SLA_Status__c = RequestConstants.SLA_BREACHED
    );
    Service_Request__c unassigned = TestDataFactory.createRequest(
      south.Id,
      TestDataFactory.AC
    );
    update new Service_Request__c(
      Id = unassigned.Id,
      SLA_Status__c = RequestConstants.SLA_AT_RISK
    );
    Service_Request__c closed = TestDataFactory.createRequest(
      south.Id,
      TestDataFactory.AC
    );
    update new Service_Request__c(
      Id = closed.Id,
      Status__c = RequestConstants.STATUS_CANCELLED
    );

    System.runAs(dispatcher) {
      Assert.areEqual(2, DispatcherBoardController.getTerritories().size());

      DispatcherBoardController.Summary all = DispatcherBoardController.getSummary(
        ''
      );
      Assert.areEqual(3, all.openRequests);
      Assert.areEqual(1, all.unassigned);
      Assert.areEqual(1, all.atRisk);
      Assert.areEqual(1, all.breached);
      Assert.areEqual(
        2,
        DispatcherBoardController.getSummary(north.Id).openRequests
      );

      Assert.areEqual(
        3,
        DispatcherBoardController.getRequests(null, false).size()
      );
      List<DispatcherBoardController.RequestRow> attention = DispatcherBoardController.getRequests(
        '',
        true
      );
      Assert.areEqual(
        2,
        attention.size(),
        'The healthy assigned request is left out'
      );
      List<DispatcherBoardController.RequestRow> northOnly = DispatcherBoardController.getRequests(
        north.Id,
        true
      );
      Assert.areEqual(1, northOnly.size());
      Assert.areEqual(late.Id, northOnly[0].id);
      Assert.areEqual('Tech 0', northOnly[0].technicianName);

      List<DispatcherBoardController.TechnicianRow> technicians = DispatcherBoardController.getTechnicians(
        north.Id
      );
      Assert.areEqual(1, technicians.size());
      Assert.areEqual(2, technicians[0].openJobs);
      Assert.areEqual('AC Repair L2', technicians[0].skills);
    }
  }

  @IsTest
  static void candidatesAreRankedLikeTheEngine() {
    setUp();
    Service_Request__c request = TestDataFactory.createRequest(
      south.Id,
      TestDataFactory.AC
    );
    Technician__c unskilled = TestDataFactory.buildTechnician(
      'Unskilled',
      south.Id,
      5
    );
    insert unskilled;
    Technician__c match = TestDataFactory.createTechnician(
      south.Id,
      ac.Id,
      1,
      5
    );

    System.runAs(dispatcher) {
      List<TechnicianCandidate> candidates = DispatcherBoardController.getCandidates(
        request.Id
      );
      Assert.areEqual(3, candidates.size());
      Assert.areEqual(
        match.Id,
        candidates[0].technicianId,
        'Territory and skill match first'
      );
      Assert.areEqual(
        unskilled.Id,
        candidates[1].technicianId,
        'Then the same territory'
      );
      Assert.isFalse(candidates[1].hasSkill);
      Assert.areEqual(technician.Id, candidates[2].technicianId);
      Assert.isFalse(candidates[2].inTerritory);
    }
    Assert.areEqual(
      match.Id,
      TestDataFactory.createRequest(south.Id, TestDataFactory.AC)
        .Assigned_Technician__c
    );
  }

  @IsTest
  static void dispatcherReassigns() {
    setUp();
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Technician__c other = TestDataFactory.createTechnician(
      south.Id,
      ac.Id,
      1,
      5
    );

    System.runAs(dispatcher) {
      DispatcherBoardController.assignTechnician(
        request.Id,
        other.Id,
        ' Customer asked ',
        false
      );
    }

    request = TestDataFactory.reload(request.Id);
    Assert.areEqual(other.Id, request.Assigned_Technician__c);
    Assert.areEqual(0, TestDataFactory.openJobs(technician.Id));
    Assert.areEqual(1, TestDataFactory.openJobs(other.Id));
    Assignment_History__c entry = [
      SELECT Method__c, Reason__c
      FROM Assignment_History__c
      WHERE Technician__c = :other.Id
    ];
    Assert.areEqual(RequestConstants.METHOD_MANUAL, entry.Method__c);
    Assert.areEqual('Customer asked', entry.Reason__c);

    System.runAs(dispatcher) {
      DispatcherBoardController.assignTechnician(
        request.Id,
        technician.Id,
        'Customer asked',
        false
      );
    }
    Assert.areEqual(
      'Customer asked',
      [
        SELECT Reason__c
        FROM Assignment_History__c
        WHERE Technician__c = :technician.Id AND Method__c = 'Manual'
      ]
      .Reason__c,
      'The same reason typed twice is kept'
    );
  }

  @IsTest
  static void capacityNeedsAnOverride() {
    setUp();
    insert TestDataFactory.buildRequests(2, north.Id, TestDataFactory.AC);
    Service_Request__c extra = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Assert.isNull(
      extra.Assigned_Technician__c,
      'Precondition: technician is full'
    );

    System.runAs(dispatcher) {
      Assert.isTrue(
        assignError(extra.Id, technician.Id, 'Urgent', false)
          .contains('maximum open jobs')
      );
      Assert.isNull(assignError(extra.Id, technician.Id, 'Urgent', true));
    }
    Assert.areEqual(3, TestDataFactory.openJobs(technician.Id));
  }

  @IsTest
  static void badInputGivesClearErrors() {
    setUp();
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Technician__c inactive = TestDataFactory.buildTechnician(
      'Gone',
      north.Id,
      5
    );
    inactive.Active__c = false;
    insert inactive;

    System.runAs(dispatcher) {
      Assert.isTrue(
        assignError(request.Id, technician.Id, 'Again', false)
          .contains('already has')
      );
      Assert.isTrue(
        assignError(request.Id, inactive.Id, 'Try', false)
          .contains('active technician')
      );
      Assert.isTrue(
        assignError(request.Id, technician.Id, ' ', false).contains('reason')
      );
    }
    update new Service_Request__c(
      Id = request.Id,
      Status__c = RequestConstants.STATUS_COMPLETED
    );
    System.runAs(dispatcher) {
      Assert.isTrue(
        assignError(request.Id, technician.Id, 'Late', false)
          .contains('completed')
      );
    }
    delete request;
    System.runAs(dispatcher) {
      Assert.isTrue(
        assignError(request.Id, technician.Id, 'Gone', false)
          .contains('no longer exists')
      );
    }
  }

  @IsTest
  static void technicianUserCannotReassign() {
    setUp();
    User person = TestDataFactory.createUser('FieldFix_Technician');
    technician.User__c = person.Id;
    update technician;
    Service_Request__c request = TestDataFactory.createRequest(
      north.Id,
      TestDataFactory.AC
    );
    Technician__c other = TestDataFactory.createTechnician(
      north.Id,
      ac.Id,
      1,
      5
    );

    System.runAs(person) {
      Assert.isNotNull(
        assignError(request.Id, other.Id, 'Pass it on', false),
        'Field security must block this'
      );
    }
    Assert.areEqual(
      technician.Id,
      TestDataFactory.reload(request.Id).Assigned_Technician__c
    );
  }
}
