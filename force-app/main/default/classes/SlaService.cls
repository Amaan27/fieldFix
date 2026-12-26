/** Calculates SLA deadlines in business hours and decides the SLA status. Sets fields only, no DML. */
public without sharing class SlaService {
  private static final Decimal MS_PER_HOUR = 3600000;

  private static Map<String, SLA_Config__mdt> configByPriority {
    get {
      if (configByPriority == null) {
        configByPriority = new Map<String, SLA_Config__mdt>();
        for (SLA_Config__mdt config : SLA_Config__mdt.getAll().values()) {
          configByPriority.put(config.Priority__c, config);
        }
      }
      return configByPriority;
    }
    set;
  }

  private static Id defaultHoursId {
    get {
      if (defaultHoursId == null) {
        defaultHoursId = [
          SELECT Id
          FROM BusinessHours
          WHERE IsDefault = TRUE
          LIMIT 1
        ]
        .Id;
      }
      return defaultHoursId;
    }
    set;
  }

  /** Sets SLA Due, At Risk From and SLA Status from priority, territory hours and Opened. */
  public static void applyDeadlines(List<Service_Request__c> requests) {
    if (requests.isEmpty()) {
      return;
    }
    Map<Id, Id> hoursByTerritory = businessHoursByTerritory(requests);
    Datetime now = System.now();
    for (Service_Request__c request : requests) {
      SLA_Config__mdt config = configByPriority.get(request.Priority__c);
      if (config == null) {
        request.SLA_Due__c = null;
        request.SLA_At_Risk_At__c = null;
      } else {
        Id hoursId = hoursByTerritory.containsKey(request.Territory__c)
          ? hoursByTerritory.get(request.Territory__c)
          : defaultHoursId;
        Decimal allowedMs = config.Hours_to_Resolve__c * MS_PER_HOUR;
        Decimal atRiskMs = allowedMs * config.At_Risk_Threshold__c / 100;
        request.SLA_Due__c = BusinessHours.add(
          hoursId,
          request.Opened_Date__c,
          allowedMs.longValue()
        );
        request.SLA_At_Risk_At__c = BusinessHours.add(
          hoursId,
          request.Opened_Date__c,
          atRiskMs.longValue()
        );
      }
      request.SLA_Status__c = statusAt(request, now);
    }
  }

  /** SLA status an open request should have at the given moment. */
  public static String statusAt(Service_Request__c request, Datetime moment) {
    if (request.SLA_Due__c == null) {
      return null;
    }
    if (moment >= request.SLA_Due__c) {
      return RequestConstants.SLA_BREACHED;
    }
    return moment >= request.SLA_At_Risk_At__c
      ? RequestConstants.SLA_AT_RISK
      : RequestConstants.SLA_ON_TRACK;
  }

  /** Stops the clock. A completed request ends as On Track (met) or Breached (missed). */
  public static void close(Service_Request__c request) {
    if (request.Closed_Date__c == null) {
      request.Closed_Date__c = System.now();
    }
    if (
      request.Status__c == RequestConstants.STATUS_COMPLETED &&
      request.SLA_Due__c != null
    ) {
      request.SLA_Status__c = request.Closed_Date__c > request.SLA_Due__c
        ? RequestConstants.SLA_BREACHED
        : RequestConstants.SLA_ON_TRACK;
    }
  }

  private static Map<Id, Id> businessHoursByTerritory(
    List<Service_Request__c> requests
  ) {
    Set<Id> territoryIds = new Set<Id>();
    for (Service_Request__c request : requests) {
      territoryIds.add(request.Territory__c);
    }
    Map<Id, Id> result = new Map<Id, Id>();
    for (Territory__c territory : [
      SELECT Id, Business_Hours__c
      FROM Territory__c
      WHERE Id IN :territoryIds AND Business_Hours__r.IsActive = TRUE
    ]) {
      result.put(territory.Id, territory.Business_Hours__c);
    }
    return result;
  }
}
