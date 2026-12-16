@isTest
private class AttendanceServiceTest {
    private static Id createCohortId() {
        Cohort__c cohortRec = new Cohort__c(
            Name = 'Test Cohort',
            Start_Date__c = Date.today()
        );
        insert cohortRec;
        return cohortRec.Id;
    }

    private static Session__c createSession(String name, Id cohortId) {
        Session__c sessionRec = new Session__c(
            Name = name,
            Cohort__c = cohortId,
            Track__c = '02_Developer'
        );
        insert sessionRec;
        return sessionRec;
    }

    @isTest
    static void shouldMarkAttendanceForSingleEligibleEnrollment() {
        Id cohortId = createCohortId();
        Session__c sessionRec = createSession('Session 1', cohortId);

        Enrollment__c enr = new Enrollment__c(
            Status__c = 'Active',
            Cohort__c = cohortId
        );
        insert enr;

        Test.startTest();
        AttendanceService.markAttendance(sessionRec.Id, new Set<Id>{ enr.Id });
        Test.stopTest();

        List<Attendance__c> created = [
            SELECT Id, Session__c, Enrollment__c, Present__c
            FROM Attendance__c
            WHERE Session__c = :sessionRec.Id
        ];
        System.assertEquals(1, created.size(), 'Expected one attendance record');
        System.assertEquals(enr.Id, created[0].Enrollment__c);
        System.assertEquals(true, created[0].Present__c);
    }

    @isTest
    static void shouldHandleBulk200EnrollmentsWithinLimits() {
        Id cohortId = createCohortId();
        Session__c sessionRec = createSession('Bulk Session', cohortId);

        List<Enrollment__c> enrollments = new List<Enrollment__c>();
        for (Integer i = 0; i < 200; i++) {
            enrollments.add(new Enrollment__c(
                Status__c = 'Active',
                Cohort__c = cohortId
            ));
        }
        insert enrollments;

        Set<Id> enrollmentIds = new Map<Id, Enrollment__c>(enrollments).keySet();

        Test.startTest();
        AttendanceService.markAttendance(sessionRec.Id, enrollmentIds);
        Test.stopTest();

        List<Attendance__c> created = [
            SELECT Id, Present__c
            FROM Attendance__c
            WHERE Session__c = :sessionRec.Id
        ];
        System.assertEquals(200, created.size(), 'Expected 200 attendance records');
        for (Attendance__c att : created) {
            System.assertEquals(true, att.Present__c, 'All bulk records should be marked Present');
        }
    }

    @isTest
    static void shouldNotCreateDuplicateAttendanceForSameSessionAndEnrollment() {
        Id cohortId = createCohortId();
        Session__c sessionRec = createSession('Dup Session', cohortId);

        Enrollment__c enr = new Enrollment__c(
            Status__c = 'Active',
            Cohort__c = cohortId
        );
        insert enr;

        insert new Attendance__c(
            Session__c = sessionRec.Id,
            Enrollment__c = enr.Id,
            Present__c = true
        );

        Test.startTest();
        AttendanceService.markAttendance(sessionRec.Id, new Set<Id>{ enr.Id });
        Test.stopTest();

        Integer countRecords = [
            SELECT count()
            FROM Attendance__c
            WHERE Session__c = :sessionRec.Id AND Enrollment__c = :enr.Id
        ];
        System.assertEquals(1, countRecords, 'Should not create a duplicate attendance record');
    }

    @isTest
    static void shouldIgnoreWithdrawnEnrollments() {
        Id cohortId = createCohortId();
        Session__c sessionRec = createSession('Withdrawn Session', cohortId);

        Enrollment__c activeEnr = new Enrollment__c(
            Status__c = 'Active',
            Cohort__c = cohortId
        );
        Enrollment__c withdrawnEnr = new Enrollment__c(
            Status__c = 'Withdrawn',
            Cohort__c = cohortId
        );
        insert new List<Enrollment__c>{ activeEnr, withdrawnEnr };

        Test.startTest();
        AttendanceService.markAttendance(
            sessionRec.Id,
            new Set<Id>{ activeEnr.Id, withdrawnEnr.Id }
        );
        Test.stopTest();

        List<Attendance__c> created = [
            SELECT Enrollment__c
            FROM Attendance__c
            WHERE Session__c = :sessionRec.Id
        ];
        System.assertEquals(1, created.size(), 'Only non-withdrawn enrollment should get attendance');
        System.assertEquals(activeEnr.Id, created[0].Enrollment__c);
    }
}
