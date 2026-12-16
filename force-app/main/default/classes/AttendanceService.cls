public inherited sharing class AttendanceService {
    private static final String WITHDRAWN_STATUS = 'Withdrawn';

    public static void markAttendance(Id sessionId, Set<Id> enrollmentIds) {
        if (!hasValidInputs(sessionId, enrollmentIds)) {
            return;
        }

        Set<Id> eligibleEnrollmentIds = fetchEligibleEnrollmentIds(enrollmentIds);
        if (eligibleEnrollmentIds.isEmpty()) {
            return;
        }

        Set<String> existingCompositeKeys = fetchExistingAttendanceKeys(sessionId, eligibleEnrollmentIds);
        List<Attendance__c> newAttendanceRecords = buildAttendanceRecords(
            sessionId,
            eligibleEnrollmentIds,
            existingCompositeKeys
        );

        if (!newAttendanceRecords.isEmpty()) {
            Database.insert(newAttendanceRecords, AccessLevel.USER_MODE);
        }
    }

    private static Boolean hasValidInputs(Id sessionId, Set<Id> enrollmentIds) {
        if (sessionId == null || enrollmentIds == null || enrollmentIds.isEmpty()) {
            return false;
        }
        Set<Id> nonNullIds = new Set<Id>(enrollmentIds);
        nonNullIds.remove(null);
        return !nonNullIds.isEmpty();
    }

    private static Set<Id> fetchEligibleEnrollmentIds(Set<Id> candidateIds) {
        Set<Id> eligibleIds = new Set<Id>();
        for (Enrollment__c record : [
            SELECT Id
            FROM Enrollment__c
            WHERE Id IN :candidateIds
              AND Status__c != :WITHDRAWN_STATUS
            WITH USER_MODE
        ]) {
            eligibleIds.add(record.Id);
        }
        return eligibleIds;
    }

    private static Set<String> fetchExistingAttendanceKeys(Id sessionId, Set<Id> enrollmentIds) {
        Set<String> keys = new Set<String>();
        for (Attendance__c existing : [
            SELECT Session__c, Enrollment__c
            FROM Attendance__c
            WHERE Session__c = :sessionId
              AND Enrollment__c IN :enrollmentIds
            WITH USER_MODE
        ]) {
            keys.add(buildCompositeKey(existing.Session__c, existing.Enrollment__c));
        }
        return keys;
    }

    private static List<Attendance__c> buildAttendanceRecords(
        Id sessionId,
        Set<Id> eligibleEnrollmentIds,
        Set<String> existingCompositeKeys
    ) {
        List<Attendance__c> toCreate = new List<Attendance__c>();
        for (Id enrollmentId : eligibleEnrollmentIds) {
            String key = buildCompositeKey(sessionId, enrollmentId);
            if (!existingCompositeKeys.contains(key)) {
                toCreate.add(new Attendance__c(
                    Session__c = sessionId,
                    Enrollment__c = enrollmentId,
                    Present__c = true
                ));
            }
        }
        return toCreate;
    }

    private static String buildCompositeKey(Id sessionId, Id enrollmentId) {
        return String.valueOf(sessionId) + ':' + String.valueOf(enrollmentId);
    }
}
