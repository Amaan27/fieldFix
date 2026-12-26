/**
 * Picks the best technician for each new request.
 * Rules: same territory, skill in the request category, below Max Open Jobs, then lowest workload,
 * then highest skill level. Called from the before insert trigger, so it only sets fields.
 *
 * Without sharing: assignment must consider every technician, whoever creates the request.
 */
public without sharing class AssignmentEngine {
  public static final String NO_TERRITORY = 'Not assigned: the request has no territory';
  public static final String NO_TECHNICIAN = 'Not assigned: no active technician in this territory';
  public static final String NO_SKILL = 'Not assigned: no technician in this territory has the required skill';
  public static final String NO_CAPACITY = 'Not assigned: every matching technician is at maximum open jobs';

  public static void assign(List<Service_Request__c> requests) {
    if (requests.isEmpty()) {
      return;
    }
    Map<Id, List<TechnicianCandidate>> candidatesByTerritory = loadCandidates(
      requests
    );
    for (Service_Request__c request : highestPriorityFirst(requests)) {
      assignOne(request, candidatesByTerritory.get(request.Territory__c));
    }
  }

  private static void assignOne(
    Service_Request__c request,
    List<TechnicianCandidate> candidates
  ) {
    if (request.Territory__c == null) {
      request.Assignment_Reason__c = NO_TERRITORY;
      return;
    }
    if (candidates == null) {
      request.Assignment_Reason__c = NO_TECHNICIAN;
      return;
    }
    TechnicianCandidate best;
    for (TechnicianCandidate candidate : candidates) {
      candidate.evaluate(request.Category__c, request.Territory__c);
      if (best == null || candidate.compareTo(best) < 0) {
        best = candidate;
      }
    }
    if (!best.hasSkill) {
      request.Assignment_Reason__c = NO_SKILL;
      return;
    }
    if (!best.hasCapacity) {
      request.Assignment_Reason__c = NO_CAPACITY;
      return;
    }
    best.addJob();
    request.Assigned_Technician__c = best.technicianId;
    request.Status__c = RequestConstants.STATUS_ASSIGNED;
    request.Assignment_Method__c = RequestConstants.METHOD_AUTO;
    request.Assignment_Reason__c = String.format(
      'Territory and skill match, level {0}, open jobs {1} of {2}',
      new List<Object>{ best.level, best.openJobs, best.maxJobs }
    );
  }

  /** When capacity is short, urgent requests get it first. Order is otherwise unchanged. */
  private static List<Service_Request__c> highestPriorityFirst(
    List<Service_Request__c> requests
  ) {
    List<Service_Request__c> high = new List<Service_Request__c>();
    List<Service_Request__c> medium = new List<Service_Request__c>();
    List<Service_Request__c> others = new List<Service_Request__c>();
    for (Service_Request__c request : requests) {
      if (request.Priority__c == RequestConstants.PRIORITY_HIGH) {
        high.add(request);
      } else if (request.Priority__c == RequestConstants.PRIORITY_MEDIUM) {
        medium.add(request);
      } else {
        others.add(request);
      }
    }
    high.addAll(medium);
    high.addAll(others);
    return high;
  }

  private static Map<Id, List<TechnicianCandidate>> loadCandidates(
    List<Service_Request__c> requests
  ) {
    Set<Id> territoryIds = new Set<Id>();
    for (Service_Request__c request : requests) {
      territoryIds.add(request.Territory__c);
    }
    territoryIds.remove(null);
    Map<Id, List<TechnicianCandidate>> result = new Map<Id, List<TechnicianCandidate>>();
    if (territoryIds.isEmpty()) {
      return result;
    }
    // FOR UPDATE makes a parallel intake wait, so two transactions cannot both take the last free slot.
    Map<Id, Technician__c> technicians = new Map<Id, Technician__c>(
      [
        SELECT
          Id,
          Name,
          Territory__c,
          Territory__r.Name,
          Current_Open_Jobs__c,
          Max_Open_Jobs__c
        FROM Technician__c
        WHERE
          Active__c = TRUE
          AND Territory__c IN :territoryIds
          AND (User__c = NULL
          OR User__r.IsActive = TRUE)
        FOR UPDATE
      ]
    );
    Map<Id, List<Technician_Skill__c>> skillsByTechnician = new Map<Id, List<Technician_Skill__c>>();
    for (Id technicianId : technicians.keySet()) {
      skillsByTechnician.put(technicianId, new List<Technician_Skill__c>());
    }
    for (Technician_Skill__c skill : [
      SELECT Technician__c, Level__c, Skill__r.Category__c
      FROM Technician_Skill__c
      WHERE Technician__c IN :technicians.keySet()
    ]) {
      skillsByTechnician.get(skill.Technician__c).add(skill);
    }
    for (Technician__c technician : technicians.values()) {
      if (!result.containsKey(technician.Territory__c)) {
        result.put(technician.Territory__c, new List<TechnicianCandidate>());
      }
      result.get(technician.Territory__c)
        .add(
          new TechnicianCandidate(
            technician,
            skillsByTechnician.get(technician.Id)
          )
        );
    }
    return result;
  }
}
