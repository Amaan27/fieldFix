/** Picklist values and developer names shared by the FieldFix classes. */
public class RequestConstants {
  public static final String STATUS_NEW = 'New';
  public static final String STATUS_ASSIGNED = 'Assigned';
  public static final String STATUS_IN_PROGRESS = 'In Progress';
  public static final String STATUS_ON_HOLD = 'On Hold';
  public static final String STATUS_COMPLETED = 'Completed';
  public static final String STATUS_CANCELLED = 'Cancelled';

  /** Statuses that use up a technician's capacity. */
  public static final Set<String> WORKLOAD_STATUSES = new Set<String>{
    STATUS_ASSIGNED,
    STATUS_IN_PROGRESS,
    STATUS_ON_HOLD
  };
  /** Statuses for which the SLA clock is still running. */
  public static final Set<String> OPEN_STATUSES = new Set<String>{
    STATUS_NEW,
    STATUS_ASSIGNED,
    STATUS_IN_PROGRESS,
    STATUS_ON_HOLD
  };

  public static final String PRIORITY_HIGH = 'High';
  public static final String PRIORITY_MEDIUM = 'Medium';
  public static final String PRIORITY_LOW = 'Low';

  public static final String SLA_ON_TRACK = 'On Track';
  public static final String SLA_AT_RISK = 'At Risk';
  public static final String SLA_BREACHED = 'Breached';

  public static final String METHOD_AUTO = 'Auto';
  public static final String METHOD_MANUAL = 'Manual';

  public static final String DISPATCHER_GROUP = 'FieldFix_Dispatchers';
  public static final String DISPATCH_NOTIFICATION = 'FieldFix_Dispatch_Alert';

  public static Boolean isOpen(Service_Request__c request) {
    return OPEN_STATUSES.contains(request.Status__c);
  }
}
