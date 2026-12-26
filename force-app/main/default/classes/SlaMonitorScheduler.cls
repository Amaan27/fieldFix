/** Starts the SLA monitor batch. Run SlaMonitorScheduler.start() once per org to schedule it hourly. */
public with sharing class SlaMonitorScheduler implements Schedulable {
  public static final String JOB_NAME = 'FieldFix SLA Monitor';
  public static final String EVERY_HOUR = '0 0 * * * ?';

  public void execute(SchedulableContext context) {
    Database.executeBatch(new SlaMonitorBatch(), SlaMonitorBatch.BATCH_SIZE);
  }

  /** Schedules the job unless it already exists. Returns the CronTrigger Id. */
  public static Id start() {
    List<CronTrigger> existing = [
      SELECT Id
      FROM CronTrigger
      WHERE CronJobDetail.Name = :JOB_NAME
      LIMIT 1
    ];
    return existing.isEmpty()
      ? System.schedule(JOB_NAME, EVERY_HOUR, new SlaMonitorScheduler())
      : existing[0].Id;
  }
}
