// Removes the hourly SLA monitor. Run before deploying Apex to an org that blocks deployments while
// jobs are scheduled, then run setup.apex again afterwards.
for (CronTrigger job : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :SlaMonitorScheduler.JOB_NAME]) {
    System.abortJob(job.Id);
}
