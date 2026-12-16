public inherited sharing class MilestoneResultTriggerHandler {
    private static final Integer MAX_ATTEMPTS = 2;

    public void beforeInsert(List<Milestone_Result__c> newList) {
        if (newList == null || newList.isEmpty()) {
            return;
        }

        Set<Id> enrollmentIds = new Set<Id>();
        Set<String> milestoneValues = new Set<String>();

        for (Milestone_Result__c rec : newList) {
            if (rec.Enrollment__c != null) {
                enrollmentIds.add(rec.Enrollment__c);
            }
            if (String.isNotBlank(rec.Milestone__c)) {
                milestoneValues.add(rec.Milestone__c);
            }
        }

        Map<String, Integer> existingCounts = new Map<String, Integer>();
        if (!enrollmentIds.isEmpty() && !milestoneValues.isEmpty()) {
            for (Milestone_Result__c existing : [
                SELECT Id, Enrollment__c, Milestone__c
                FROM Milestone_Result__c
                WHERE Enrollment__c IN :enrollmentIds
                AND Milestone__c IN :milestoneValues
            ]) {
                String key = buildKey(existing.Enrollment__c, existing.Milestone__c);
                Integer current = existingCounts.containsKey(key) ? existingCounts.get(key) : 0;
                existingCounts.put(key, current + 1);
            }
        }

        Map<String, Integer> batchCounts = new Map<String, Integer>();
        for (Milestone_Result__c rec : newList) {
            if (rec.Enrollment__c == null || String.isBlank(rec.Milestone__c)) {
                continue;
            }
            String key = buildKey(rec.Enrollment__c, rec.Milestone__c);
            Integer priorCount = existingCounts.containsKey(key) ? existingCounts.get(key) : 0;
            Integer inBatchCount = batchCounts.containsKey(key) ? batchCounts.get(key) : 0;
            Integer totalBeforeThis = priorCount + inBatchCount;

            if (totalBeforeThis >= MAX_ATTEMPTS) {
                rec.addError('An associate cannot have more than two Milestone Result records for the same milestone on the same enrollment.');
            } else {
                if (totalBeforeThis == 1) {
                    rec.Retake__c = true;
                }
                batchCounts.put(key, inBatchCount + 1);
            }
        }
    }

    public void beforeUpdate(List<Milestone_Result__c> newList, Map<Id, Milestone_Result__c> oldMap) {
    }

    public void afterInsert(List<Milestone_Result__c> newList) {
        EnrollmentService.recalculateStatus(collectEnrollmentIds(newList));
    }

    public void afterUpdate(List<Milestone_Result__c> newList, Map<Id, Milestone_Result__c> oldMap) {
        if (newList == null || newList.isEmpty() || oldMap == null) {
            return;
        }

        Set<Id> changedEnrollmentIds = new Set<Id>();
        for (Milestone_Result__c rec : newList) {
            Milestone_Result__c oldRec = oldMap.get(rec.Id);
            if (oldRec == null) {
                continue;
            }
            if (
                rec.Score__c != oldRec.Score__c ||
                rec.Enrollment__c != oldRec.Enrollment__c ||
                rec.Milestone__c != oldRec.Milestone__c ||
                rec.Retake__c != oldRec.Retake__c
            ) {
                if (rec.Enrollment__c != null) {
                    changedEnrollmentIds.add(rec.Enrollment__c);
                }
                if (oldRec.Enrollment__c != null) {
                    changedEnrollmentIds.add(oldRec.Enrollment__c);
                }
            }
        }

        EnrollmentService.recalculateStatus(changedEnrollmentIds);
    }

    public void afterDelete(List<Milestone_Result__c> oldList) {
        EnrollmentService.recalculateStatus(collectEnrollmentIds(oldList));
    }

    public void afterUndelete(List<Milestone_Result__c> newList) {
        EnrollmentService.recalculateStatus(collectEnrollmentIds(newList));
    }

    private Set<Id> collectEnrollmentIds(List<Milestone_Result__c> records) {
        Set<Id> ids = new Set<Id>();
        if (records == null) {
            return ids;
        }
        for (Milestone_Result__c rec : records) {
            if (rec.Enrollment__c != null) {
                ids.add(rec.Enrollment__c);
            }
        }
        return ids;
    }

    private String buildKey(Id enrollmentId, String milestoneValue) {
        return String.valueOf(enrollmentId) + '|' + milestoneValue;
    }
}
