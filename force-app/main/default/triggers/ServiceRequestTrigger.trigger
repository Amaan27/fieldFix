trigger ServiceRequestTrigger on Service_Request__c(
  before insert,
  before update,
  after insert,
  after update,
  after delete,
  after undelete
) {
  new ServiceRequestTriggerHandler().run();
}
