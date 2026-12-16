@isTest
public inherited sharing class TestDataFactory {
    public static Cohort__c createCohort(String name, Date startDate, Boolean doInsert) {
        Cohort__c cohort = new Cohort__c(
            Name = name,
            Start_Date__c = startDate != null ? startDate : Date.today()
        );
        if (doInsert) {
            insert cohort;
        }
        return cohort;
    }

    public static Enrollment__c createEnrollment(Id cohortId, String status, Boolean doInsert) {
        Enrollment__c enrollment = new Enrollment__c(
            Cohort__c = cohortId,
            Status__c = status != null ? status : 'Active'
        );
        if (doInsert) {
            insert enrollment;
        }
        return enrollment;
    }

    public static Milestone_Result__c buildResult(
        Id enrollmentId,
        String milestoneValue,
        Decimal score,
        Boolean retake
    ) {
        return new Milestone_Result__c(
            Enrollment__c = enrollmentId,
            Milestone__c = milestoneValue,
            Score__c = score,
            Retake__c = retake != null ? retake : false
        );
    }

    public static List<Milestone_Result__c> createBulkResults(
        List<Enrollment__c> enrollments,
        String milestoneValue,
        Decimal score,
        Boolean doInsert
    ) {
        List<Milestone_Result__c> results = new List<Milestone_Result__c>();
        for (Enrollment__c enr : enrollments) {
            results.add(buildResult(enr.Id, milestoneValue, score, false));
        }
        if (doInsert && !results.isEmpty()) {
            insert results;
        }
        return results;
    }
}
