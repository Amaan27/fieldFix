/** Builds test records. Methods named "build" do not insert, methods named "create" do. */
@IsTest
public class TestDataFactory {
  public static final String AC = 'AC Repair';
  public static final String ELECTRICAL = 'Electrical';

  public static Territory__c createTerritory(String name) {
    Territory__c territory = new Territory__c(Name = name);
    insert territory;
    return territory;
  }

  public static Skill__c createSkill(String category) {
    Skill__c skill = new Skill__c(Name = category, Category__c = category);
    insert skill;
    return skill;
  }

  public static Technician__c buildTechnician(
    String name,
    Id territoryId,
    Integer maxJobs
  ) {
    return new Technician__c(
      Name = name,
      Territory__c = territoryId,
      Active__c = true,
      Max_Open_Jobs__c = maxJobs
    );
  }

  /** Creates technicians named "Tech 0", "Tech 1"... who all hold the skill at the given level. */
  public static List<Technician__c> createTechnicians(
    Integer count,
    Id territoryId,
    Id skillId,
    Integer level,
    Integer maxJobs
  ) {
    List<Technician__c> technicians = new List<Technician__c>();
    for (Integer i = 0; i < count; i++) {
      technicians.add(buildTechnician('Tech ' + i, territoryId, maxJobs));
    }
    insert technicians;
    List<Technician_Skill__c> links = new List<Technician_Skill__c>();
    for (Technician__c technician : technicians) {
      links.add(
        new Technician_Skill__c(
          Technician__c = technician.Id,
          Skill__c = skillId,
          Level__c = level
        )
      );
    }
    insert links;
    return technicians;
  }

  public static Technician__c createTechnician(
    Id territoryId,
    Id skillId,
    Integer level,
    Integer maxJobs
  ) {
    return createTechnicians(1, territoryId, skillId, level, maxJobs)[0];
  }

  public static List<Service_Request__c> buildRequests(
    Integer count,
    Id territoryId,
    String category
  ) {
    List<Service_Request__c> requests = new List<Service_Request__c>();
    for (Integer i = 0; i < count; i++) {
      requests.add(
        new Service_Request__c(
          Territory__c = territoryId,
          Category__c = category,
          Priority__c = RequestConstants.PRIORITY_MEDIUM,
          Status__c = RequestConstants.STATUS_NEW
        )
      );
    }
    return requests;
  }

  public static Service_Request__c createRequest(
    Id territoryId,
    String category
  ) {
    Service_Request__c request = buildRequests(1, territoryId, category)[0];
    insert request;
    return reload(request.Id);
  }

  public static Service_Request__c reload(Id requestId) {
    return [
      SELECT
        Id,
        Name,
        OwnerId,
        Status__c,
        Priority__c,
        Category__c,
        Territory__c,
        Assigned_Technician__c,
        Assignment_Method__c,
        Assignment_Reason__c,
        SLA_Due__c,
        SLA_At_Risk_At__c,
        SLA_Status__c,
        Opened_Date__c,
        Closed_Date__c
      FROM Service_Request__c
      WHERE Id = :requestId
    ];
  }

  public static Decimal openJobs(Id technicianId) {
    return [
      SELECT Current_Open_Jobs__c
      FROM Technician__c
      WHERE Id = :technicianId
    ]
    .Current_Open_Jobs__c;
  }

  /** A user with a bare profile, so the permission set is the only source of access. */
  public static User createUser(String permissionSetName) {
    String unique =
      String.valueOf(Crypto.getRandomInteger()).replace('-', '') +
      System.now().getTime();
    User person = new User(
      LastName = permissionSetName.right(40),
      Alias = 'ffuser',
      Email = 'fieldfix@example.com',
      Username = 'ff' + unique + '@example.com',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
      ]
      .Id,
      TimeZoneSidKey = 'GMT',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert person;
      insert new PermissionSetAssignment(
        AssigneeId = person.Id,
        PermissionSetId = [
          SELECT Id
          FROM PermissionSet
          WHERE Name = :permissionSetName
        ]
        .Id
      );
    }
    return person;
  }
}
