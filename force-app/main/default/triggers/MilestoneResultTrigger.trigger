trigger MilestoneResultTrigger on Milestone_Result__c (
    before insert,
    before update,
    after insert,
    after update,
    after delete,
    after undelete
) {
    MilestoneResultTriggerHandler handler = new MilestoneResultTriggerHandler();

    if (Trigger.isBefore) {
        if (Trigger.isInsert) {
            handler.beforeInsert(Trigger.new);
        } else if (Trigger.isUpdate) {
            handler.beforeUpdate(Trigger.new, Trigger.oldMap);
        }
    } else if (Trigger.isAfter) {
        if (Trigger.isInsert) {
            handler.afterInsert(Trigger.new);
        } else if (Trigger.isUpdate) {
            handler.afterUpdate(Trigger.new, Trigger.oldMap);
        } else if (Trigger.isDelete) {
            handler.afterDelete(Trigger.old);
        } else if (Trigger.isUndelete) {
            handler.afterUndelete(Trigger.new);
        }
    }
}
