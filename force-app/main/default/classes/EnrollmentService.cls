public inherited sharing class EnrollmentService {
    private static final Decimal PASSING_SCORE = 80;
    private static final Integer MAX_ATTEMPTS = 2;

    public static void recalculateStatus(Set<Id> enrollmentIds) {
        if (enrollmentIds == null || enrollmentIds.isEmpty()) {
            return;
        }

        Map<Id, Enrollment__c> eligibleEnrollments = new Map<Id, Enrollment__c>();
        for (Enrollment__c enr : [
            SELECT Id, Status__c
            FROM Enrollment__c
            WHERE Id IN :enrollmentIds
        ]) {
            if (enr.Status__c != 'Graduated' && enr.Status__c != 'Withdrawn') {
                eligibleEnrollments.put(enr.Id, enr);
            }
        }

        if (eligibleEnrollments.isEmpty()) {
            return;
        }

        Map<Id, Map<String, List<Milestone_Result__c>>> resultsByEnrollmentAndMilestone =
            new Map<Id, Map<String, List<Milestone_Result__c>>>();

        for (Id enrId : eligibleEnrollments.keySet()) {
            resultsByEnrollmentAndMilestone.put(enrId, new Map<String, List<Milestone_Result__c>>());
        }

        for (Milestone_Result__c res : [
            SELECT Id, Enrollment__c, Milestone__c, Score__c, Retake__c
            FROM Milestone_Result__c
            WHERE Enrollment__c IN :eligibleEnrollments.keySet()
        ]) {
            if (String.isBlank(res.Milestone__c)) {
                continue;
            }
            Map<String, List<Milestone_Result__c>> byMilestone =
                resultsByEnrollmentAndMilestone.get(res.Enrollment__c);
            if (!byMilestone.containsKey(res.Milestone__c)) {
                byMilestone.put(res.Milestone__c, new List<Milestone_Result__c>());
            }
            byMilestone.get(res.Milestone__c).add(res);
        }

        List<Enrollment__c> toUpdate = new List<Enrollment__c>();

        for (Id enrId : eligibleEnrollments.keySet()) {
            Enrollment__c enr = eligibleEnrollments.get(enrId);
            Map<String, List<Milestone_Result__c>> byMilestone =
                resultsByEnrollmentAndMilestone.get(enrId);

            Boolean hasUnrecoverableFailure = false;
            Boolean allMilestonesPassed = true;

            if (byMilestone != null && !byMilestone.isEmpty()) {
                for (String milestoneVal : byMilestone.keySet()) {
                    List<Milestone_Result__c> attempts = byMilestone.get(milestoneVal);
                    Boolean milestonePassed = false;

                    for (Milestone_Result__c attempt : attempts) {
                        if (attempt.Score__c != null && attempt.Score__c >= PASSING_SCORE) {
                            milestonePassed = true;
                            break;
                        }
                    }

                    if (!milestonePassed) {
                        allMilestonesPassed = false;
                        Integer retakesLeft = Math.max(0, MAX_ATTEMPTS - attempts.size());
                        if (retakesLeft == 0) {
                            hasUnrecoverableFailure = true;
                        }
                    }
                }
            }

            String nextStatus = enr.Status__c;
            if (hasUnrecoverableFailure) {
                nextStatus = 'At_Risk';
            } else if (allMilestonesPassed) {
                nextStatus = 'Active';
            }

            if (nextStatus != enr.Status__c) {
                enr.Status__c = nextStatus;
                toUpdate.add(enr);
            }
        }

        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
    }
}
