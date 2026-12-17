trigger SessionTrigger on Session__c(after insert) {
  if (
    Trigger.isAfter &&
    Trigger.isInsert &&
    Trigger.new != null &&
    !Trigger.new.isEmpty()
  ) {
    Set<Id> insertedSessionIds = new Set<Id>();
    for (Session__c s : Trigger.new) {
      if (s.Session_Date__c != null) {
        insertedSessionIds.add(s.Id);
      }
    }
    if (!insertedSessionIds.isEmpty()) {
      System.enqueueJob(new HolidaySessionQueueable(insertedSessionIds));
    }
  }
}
