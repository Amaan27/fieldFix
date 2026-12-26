/**
 * A technician measured against one request. The single place where ranking rules live, used by
 * both the assignment engine and the reassign dialog so they can never disagree.
 */
public class TechnicianCandidate implements Comparable {
  @AuraEnabled
  public Id technicianId { get; private set; }
  @AuraEnabled
  public String name { get; private set; }
  @AuraEnabled
  public String territoryName { get; private set; }
  @AuraEnabled
  public Integer openJobs { get; private set; }
  @AuraEnabled
  public Integer maxJobs { get; private set; }
  /** Highest level held for the request category. 0 = no matching skill. */
  @AuraEnabled
  public Integer level { get; private set; }
  @AuraEnabled
  public Boolean inTerritory { get; private set; }
  @AuraEnabled
  public Boolean hasSkill {
    get {
      return level > 0;
    }
  }
  @AuraEnabled
  public Boolean hasCapacity {
    get {
      return openJobs < maxJobs;
    }
  }

  private Id territoryId;
  private Map<String, Integer> levelByCategory = new Map<String, Integer>();

  public TechnicianCandidate(
    Technician__c technician,
    List<Technician_Skill__c> skills
  ) {
    technicianId = technician.Id;
    name = technician.Name;
    territoryId = technician.Territory__c;
    territoryName = technician.Territory__r?.Name;
    openJobs = technician.Current_Open_Jobs__c == null
      ? 0
      : technician.Current_Open_Jobs__c.intValue();
    maxJobs = technician.Max_Open_Jobs__c == null
      ? 0
      : technician.Max_Open_Jobs__c.intValue();
    for (Technician_Skill__c skill : skills) {
      Integer skillLevel = skill.Level__c.intValue();
      Integer known = levelByCategory.get(skill.Skill__r.Category__c);
      if (known == null || skillLevel > known) {
        levelByCategory.put(skill.Skill__r.Category__c, skillLevel);
      }
    }
    level = 0;
    inTerritory = false;
  }

  /** Points this candidate at a request. Call before reading level, inTerritory or comparing. */
  public void evaluate(String category, Id requestTerritoryId) {
    level = levelByCategory.containsKey(category)
      ? levelByCategory.get(category)
      : 0;
    inTerritory =
      requestTerritoryId != null &&
      territoryId == requestTerritoryId;
  }

  /** Reserves one job in memory so later requests in the same transaction see the new workload. */
  public void addJob() {
    openJobs++;
  }

  /** Best first: territory, skill, capacity, lowest workload, highest level, then Id for stable results. */
  public Integer compareTo(Object other) {
    TechnicianCandidate that = (TechnicianCandidate) other;
    if (inTerritory != that.inTerritory) {
      return inTerritory ? -1 : 1;
    }
    if (hasSkill != that.hasSkill) {
      return hasSkill ? -1 : 1;
    }
    if (hasCapacity != that.hasCapacity) {
      return hasCapacity ? -1 : 1;
    }
    if (openJobs != that.openJobs) {
      return openJobs < that.openJobs ? -1 : 1;
    }
    if (level != that.level) {
      return level > that.level ? -1 : 1;
    }
    return String.valueOf(technicianId)
      .compareTo(String.valueOf(that.technicianId));
  }
}
