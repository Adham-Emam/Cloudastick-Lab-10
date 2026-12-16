@isTest
private class AttendanceServiceTest {
    @isTest
    static void testSingleEnrollment() {
        Session__c sessionRec = new Session__c(Name = 'Session 1');
        insert sessionRec;

        Enrollment__c enr = new Enrollment__c(Name = 'Enr 1', Status__c = 'Enrolled');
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
    static void testBulk200Enrollments() {
        Session__c sessionRec = new Session__c(Name = 'Bulk Session');
        insert sessionRec;

        List<Enrollment__c> enrollments = new List<Enrollment__c>();
        for (Integer i = 0; i < 200; i++) {
            enrollments.add(new Enrollment__c(Name = 'Enr ' + i, Status__c = 'Enrolled'));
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
    static void testDuplicateIgnored() {
        Session__c sessionRec = new Session__c(Name = 'Dup Session');
        insert sessionRec;

        Enrollment__c enr = new Enrollment__c(Name = 'Enr Dup', Status__c = 'Enrolled');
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
    static void testWithdrawnIgnored() {
        Session__c sessionRec = new Session__c(Name = 'Withdrawn Session');
        insert sessionRec;

        Enrollment__c activeEnr = new Enrollment__c(Name = 'Active', Status__c = 'Enrolled');
        Enrollment__c withdrawnEnr = new Enrollment__c(Name = 'Withdrawn', Status__c = 'Withdrawn');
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
