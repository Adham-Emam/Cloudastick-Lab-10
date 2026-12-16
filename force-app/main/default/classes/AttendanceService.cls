public inherited sharing class AttendanceService {
    public static void markAttendance(Id sessionId, Set<Id> enrollmentIds) {
        if (sessionId == null || enrollmentIds == null || enrollmentIds.isEmpty()) {
            return;
        }

        // 1. Fetch active (non-withdrawn) enrollments in one query
        Map<Id, Enrollment__c> validEnrollments = new Map<Id, Enrollment__c>([
            SELECT Id
            FROM Enrollment__c
            WHERE Id IN :enrollmentIds
              AND Status__c != 'Withdrawn'
            WITH USER_MODE
        ]);

        if (validEnrollments.isEmpty()) {
            return;
        }

        // 2. Find enrollments that already have an attendance record for this session
        Set<Id> alreadyMarkedIds = new Set<Id>();
        for (Attendance__c existing : [
            SELECT Enrollment__c
            FROM Attendance__c
            WHERE Session__c = :sessionId
              AND Enrollment__c IN :validEnrollments.keySet()
            WITH USER_MODE
        ]) {
            alreadyMarkedIds.add(existing.Enrollment__c);
        }

        // 3. Build records to insert in memory
        List<Attendance__c> recordsToInsert = new List<Attendance__c>();
        for (Id enrId : validEnrollments.keySet()) {
            if (!alreadyMarkedIds.contains(enrId)) {
                recordsToInsert.add(new Attendance__c(
                    Session__c = sessionId,
                    Enrollment__c = enrId,
                    Present__c = true
                ));
            }
        }

        // 4. Single DML operation
        if (!recordsToInsert.isEmpty()) {
            insert as user recordsToInsert;
        }
    }
}
