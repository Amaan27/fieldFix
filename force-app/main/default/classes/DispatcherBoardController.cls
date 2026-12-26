/**
 * Server side of the dispatcher board. Every query and update runs in user mode, so object, field
 * and record access of the signed-in user always apply.
 */
public with sharing class DispatcherBoardController {
  private static final Integer MAX_ROWS = 200;

  public class Option {
    @AuraEnabled
    public String label;
    @AuraEnabled
    public String value;
  }

  public class Summary {
    @AuraEnabled
    public Integer openRequests = 0;
    @AuraEnabled
    public Integer unassigned = 0;
    @AuraEnabled
    public Integer atRisk = 0;
    @AuraEnabled
    public Integer breached = 0;
  }

  public class RequestRow {
    @AuraEnabled
    public Id id;
    @AuraEnabled
    public String name;
    @AuraEnabled
    public String accountName;
    @AuraEnabled
    public String category;
    @AuraEnabled
    public String priority;
    @AuraEnabled
    public String status;
    @AuraEnabled
    public String territoryName;
    @AuraEnabled
    public Id technicianId;
    @AuraEnabled
    public String technicianName;
    @AuraEnabled
    public String reason;
    @AuraEnabled
    public Datetime slaDue;
    @AuraEnabled
    public String slaStatus;
  }

  public class TechnicianRow {
    @AuraEnabled
    public Id id;
    @AuraEnabled
    public String name;
    @AuraEnabled
    public String territoryName;
    @AuraEnabled
    public Integer openJobs;
    @AuraEnabled
    public Integer maxJobs;
    @AuraEnabled
    public String skills;
  }

  @AuraEnabled(cacheable=true)
  public static List<Option> getTerritories() {
    List<Option> options = new List<Option>();
    for (Territory__c territory : [
      SELECT Id, Name
      FROM Territory__c
      WITH USER_MODE
      ORDER BY Name
      LIMIT :MAX_ROWS
    ]) {
      Option item = new Option();
      item.label = territory.Name;
      item.value = territory.Id;
      options.add(item);
    }
    return options;
  }

  @AuraEnabled(cacheable=true)
  public static Summary getSummary(String territoryId) {
    Summary result = new Summary();
    String query =
      'SELECT Status__c status, SLA_Status__c sla, COUNT(Id) total FROM Service_Request__c ' +
      'WHERE Status__c IN :openStatuses' +
      territoryFilter(territoryId) +
      ' GROUP BY Status__c, SLA_Status__c';
    for (
      AggregateResult row : (List<AggregateResult>) runQuery(query, territoryId)
    ) {
      Integer total = (Integer) row.get('total');
      result.openRequests += total;
      if (row.get('status') == RequestConstants.STATUS_NEW) {
        result.unassigned += total;
      }
      if (row.get('sla') == RequestConstants.SLA_AT_RISK) {
        result.atRisk += total;
      } else if (row.get('sla') == RequestConstants.SLA_BREACHED) {
        result.breached += total;
      }
    }
    return result;
  }

  /** Open requests, soonest deadline first. attentionOnly keeps unassigned, at risk and breached ones. */
  @AuraEnabled(cacheable=true)
  public static List<RequestRow> getRequests(
    String territoryId,
    Boolean attentionOnly
  ) {
    String query =
      'SELECT Id, Name, Account__r.Name, Category__c, Priority__c, Status__c, Territory__r.Name, ' +
      'Assigned_Technician__c, Assigned_Technician__r.Name, Assignment_Reason__c, SLA_Due__c, SLA_Status__c ' +
      'FROM Service_Request__c WHERE Status__c IN :openStatuses' +
      territoryFilter(territoryId) +
      (attentionOnly == true
        ? ' AND (Assigned_Technician__c = NULL OR SLA_Status__c IN :riskStatuses)'
        : '') +
      ' ORDER BY SLA_Due__c ASC NULLS LAST, Name LIMIT :maxRows';
    List<RequestRow> rows = new List<RequestRow>();
    for (
      Service_Request__c request : (List<Service_Request__c>) runQuery(
        query,
        territoryId
      )
    ) {
      RequestRow row = new RequestRow();
      row.id = request.Id;
      row.name = request.Name;
      row.accountName = request.Account__r?.Name;
      row.category = request.Category__c;
      row.priority = request.Priority__c;
      row.status = request.Status__c;
      row.territoryName = request.Territory__r?.Name;
      row.technicianId = request.Assigned_Technician__c;
      row.technicianName = request.Assigned_Technician__r?.Name;
      row.reason = request.Assignment_Reason__c;
      row.slaDue = request.SLA_Due__c;
      row.slaStatus = request.SLA_Status__c;
      rows.add(row);
    }
    return rows;
  }

  @AuraEnabled(cacheable=true)
  public static List<TechnicianRow> getTechnicians(String territoryId) {
    String query =
      'SELECT Id, Name, Territory__r.Name, Current_Open_Jobs__c, Max_Open_Jobs__c, ' +
      '(SELECT Skill__r.Name, Level__c FROM Technician_Skills__r ORDER BY Level__c DESC, Skill__r.Name) ' +
      'FROM Technician__c WHERE Active__c = TRUE' +
      territoryFilter(territoryId) +
      ' ORDER BY Current_Open_Jobs__c DESC NULLS LAST, Name LIMIT :maxRows';
    List<TechnicianRow> rows = new List<TechnicianRow>();
    for (
      Technician__c technician : (List<Technician__c>) runQuery(
        query,
        territoryId
      )
    ) {
      List<String> skills = new List<String>();
      for (Technician_Skill__c skill : technician.Technician_Skills__r) {
        skills.add(skill.Skill__r.Name + ' L' + skill.Level__c.intValue());
      }
      TechnicianRow row = new TechnicianRow();
      row.id = technician.Id;
      row.name = technician.Name;
      row.territoryName = technician.Territory__r?.Name;
      row.openJobs = technician.Current_Open_Jobs__c == null
        ? 0
        : technician.Current_Open_Jobs__c.intValue();
      row.maxJobs = technician.Max_Open_Jobs__c.intValue();
      row.skills = String.join(skills, ', ');
      rows.add(row);
    }
    return rows;
  }

  /** Active technicians for the reassign dialog, best match first. The current one is left out. */
  @AuraEnabled
  public static List<TechnicianCandidate> getCandidates(Id requestId) {
    Service_Request__c request = loadRequest(requestId);
    List<TechnicianCandidate> candidates = new List<TechnicianCandidate>();
    for (Technician__c technician : [
      SELECT
        Id,
        Name,
        Territory__c,
        Territory__r.Name,
        Current_Open_Jobs__c,
        Max_Open_Jobs__c,
        (SELECT Level__c, Skill__r.Category__c FROM Technician_Skills__r)
      FROM Technician__c
      WHERE Active__c = TRUE AND Id != :request.Assigned_Technician__c
      WITH USER_MODE
      LIMIT 1000
    ]) {
      TechnicianCandidate candidate = new TechnicianCandidate(
        technician,
        technician.Technician_Skills__r
      );
      candidate.evaluate(request.Category__c, request.Territory__c);
      candidates.add(candidate);
    }
    candidates.sort();
    return candidates;
  }

  /** Manual assignment or reassignment. Workload, history and sharing follow in the trigger. */
  @AuraEnabled
  public static void assignTechnician(
    Id requestId,
    Id technicianId,
    String reason,
    Boolean allowOverCapacity
  ) {
    Service_Request__c request = loadRequest(requestId);
    if (!RequestConstants.isOpen(request)) {
      throw error(
        'This request is already ' +
          request.Status__c.toLowerCase() +
          ' and cannot be reassigned.'
      );
    }
    if (String.isBlank(reason)) {
      throw error('Enter a reason for the assignment.');
    }
    if (request.Assigned_Technician__c == technicianId) {
      throw error('This technician already has the request.');
    }
    List<Technician__c> technicians = [
      SELECT Name, Active__c, Current_Open_Jobs__c, Max_Open_Jobs__c
      FROM Technician__c
      WHERE Id = :technicianId
      WITH USER_MODE
    ];
    if (technicians.isEmpty() || !technicians[0].Active__c) {
      throw error('Choose an active technician.');
    }
    Technician__c technician = technicians[0];
    if (
      allowOverCapacity != true &&
      technician.Current_Open_Jobs__c >= technician.Max_Open_Jobs__c
    ) {
      throw error(
        technician.Name +
        ' is at maximum open jobs. Tick the override box to assign anyway.'
      );
    }
    try {
      ServiceRequestTriggerHandler.markReasonSupplied(requestId);
      update as user new Service_Request__c(
        Id = requestId,
        Assigned_Technician__c = technicianId,
        Assignment_Reason__c = reason.trim().left(255)
      );
    } catch (DmlException e) {
      throw error(e.getDmlMessage(0));
    } catch (SecurityException e) {
      throw error('You do not have permission to assign technicians.');
    }
  }

  private static Service_Request__c loadRequest(Id requestId) {
    List<Service_Request__c> requests = [
      SELECT Id, Status__c, Category__c, Territory__c, Assigned_Technician__c
      FROM Service_Request__c
      WHERE Id = :requestId
      WITH USER_MODE
    ];
    if (requests.isEmpty()) {
      throw error('This request no longer exists or you cannot see it.');
    }
    return requests[0];
  }

  private static String territoryFilter(String territoryId) {
    return String.isBlank(territoryId)
      ? ''
      : ' AND Territory__c = :territoryId';
  }

  private static List<SObject> runQuery(String query, String territoryId) {
    Map<String, Object> binds = new Map<String, Object>{
      'territoryId' => territoryId,
      'openStatuses' => RequestConstants.OPEN_STATUSES,
      'riskStatuses' => new Set<String>{
        RequestConstants.SLA_AT_RISK,
        RequestConstants.SLA_BREACHED
      },
      'maxRows' => MAX_ROWS
    };
    return Database.queryWithBinds(query, binds, AccessLevel.USER_MODE);
  }

  private static AuraHandledException error(String message) {
    AuraHandledException result = new AuraHandledException(message);
    result.setMessage(message);
    return result;
  }
}
