// Run once per org. Puts you in both notification groups and schedules the hourly SLA monitor.
// Safe to run again. Add real dispatchers and managers to the groups in Setup > Public Groups.
Set<String> names = new Set<String>{ 'FieldFix_Dispatchers', 'FieldFix_Service_Managers' };
Id me = UserInfo.getUserId();
Set<Id> joined = new Set<Id>();
for (GroupMember member : [SELECT GroupId FROM GroupMember WHERE UserOrGroupId = :me AND Group.DeveloperName IN :names]) {
    joined.add(member.GroupId);
}
List<GroupMember> members = new List<GroupMember>();
for (Group item : [SELECT Id FROM Group WHERE DeveloperName IN :names AND Type = 'Regular']) {
    if (!joined.contains(item.Id)) {
        members.add(new GroupMember(GroupId = item.Id, UserOrGroupId = me));
    }
}
insert members;
System.debug('Joined groups: ' + members.size() + ', SLA monitor job: ' + SlaMonitorScheduler.start());
