@isTest
private class Milestone4Tests {
  private static final String TEST_TRACK = '01_Admin';

  private class NagerSuccessMock implements HttpCalloutMock {
    public HTTPResponse respond(HTTPRequest req) {
      HttpResponse res = new HttpResponse();
      res.setHeader('Content-Type', 'application/json');
      res.setStatusCode(200);
      res.setBody(
        '[{"date":"2026-12-25","localName":"Christmas Day","name":"Christmas Day","countryCode":"EG"}]'
      );
      return res;
    }
  }

  private class NagerErrorMock implements HttpCalloutMock {
    public HTTPResponse respond(HTTPRequest req) {
      HttpResponse res = new HttpResponse();
      res.setStatusCode(500);
      res.setBody('{"error":"Internal Server Error"}');
      return res;
    }
  }

  @testSetup
  static void setupTestData() {
    Cohort__c runningCohort = new Cohort__c(
      Name = 'Running Cohort',
      Status__c = 'Running',
      Start_Date__c = Date.today().addDays(-20)
    );
    Cohort__c plannedCohort = new Cohort__c(
      Name = 'Planned Cohort',
      Status__c = 'Planned',
      Start_Date__c = Date.today().addDays(10)
    );
    insert new List<Cohort__c>{ runningCohort, plannedCohort };

    Session__c s1 = new Session__c(
      Cohort__c = runningCohort.Id,
      Session_Date__c = Date.today().addDays(-10),
      Day__c = 1,
      Track__c = TEST_TRACK
    );
    Session__c s2 = new Session__c(
      Cohort__c = runningCohort.Id,
      Session_Date__c = Date.today().addDays(-5),
      Day__c = 2,
      Track__c = TEST_TRACK
    );
    Session__c s3 = new Session__c(
      Cohort__c = runningCohort.Id,
      Session_Date__c = Date.today().addDays(-2),
      Day__c = 3,
      Track__c = TEST_TRACK
    );
    Session__c s4 = new Session__c(
      Cohort__c = runningCohort.Id,
      Session_Date__c = Date.today().addDays(-1),
      Day__c = 4,
      Track__c = TEST_TRACK
    );
    Session__c s5 = new Session__c(
      Cohort__c = runningCohort.Id,
      Session_Date__c = Date.today().addDays(-1),
      Day__c = 5,
      Track__c = TEST_TRACK
    );
    Session__c futureSession = new Session__c(
      Cohort__c = runningCohort.Id,
      Session_Date__c = Date.today().addDays(3),
      Day__c = 6,
      Track__c = TEST_TRACK
    );
    insert new List<Session__c>{ s1, s2, s3, s4, s5, futureSession };

    Enrollment__c lowAttEnr = new Enrollment__c(
      Cohort__c = runningCohort.Id,
      Status__c = 'Active'
    );
    Enrollment__c goodAttEnr = new Enrollment__c(
      Cohort__c = runningCohort.Id,
      Status__c = 'Active'
    );
    Enrollment__c plannedEnr = new Enrollment__c(
      Cohort__c = plannedCohort.Id,
      Status__c = 'Active'
    );
    insert new List<Enrollment__c>{ lowAttEnr, goodAttEnr, plannedEnr };

    List<Attendance__c> attendances = new List<Attendance__c>{
      // lowAttEnr: attended 2 of 5 held sessions = 40% (< 80%)
      new Attendance__c(
        Enrollment__c = lowAttEnr.Id,
        Session__c = s1.Id,
        Present__c = true
      ),
      new Attendance__c(
        Enrollment__c = lowAttEnr.Id,
        Session__c = s2.Id,
        Present__c = true
      ),
      // goodAttEnr: attended 4 of 5 held sessions = 80% (>= 80%)
      new Attendance__c(
        Enrollment__c = goodAttEnr.Id,
        Session__c = s1.Id,
        Present__c = true
      ),
      new Attendance__c(
        Enrollment__c = goodAttEnr.Id,
        Session__c = s2.Id,
        Present__c = true
      ),
      new Attendance__c(
        Enrollment__c = goodAttEnr.Id,
        Session__c = s3.Id,
        Present__c = true
      ),
      new Attendance__c(
        Enrollment__c = goodAttEnr.Id,
        Session__c = s4.Id,
        Present__c = true
      )
    };
    insert attendances;
  }

  @isTest
  static void shouldMarkLowAttendanceActiveEnrollmentsAtRiskInRunningCohort() {
    List<Enrollment__c> enrollments = [
      SELECT Id, Status__c, Cohort__r.Name
      FROM Enrollment__c
    ];
    List<Attendance__c> atts = [SELECT Enrollment__c FROM Attendance__c];
    Map<Id, Integer> counts = new Map<Id, Integer>();
    for (Attendance__c a : atts) {
      counts.put(
        a.Enrollment__c,
        (counts.containsKey(a.Enrollment__c)
          ? counts.get(a.Enrollment__c)
          : 0) + 1
      );
    }

    Id lowId;
    Id goodId;
    Id plannedId;
    for (Enrollment__c e : enrollments) {
      if (e.Cohort__r.Name == 'Running Cohort') {
        Integer c = counts.containsKey(e.Id) ? counts.get(e.Id) : 0;
        if (c == 2)
          lowId = e.Id;
        if (c == 4)
          goodId = e.Id;
      } else {
        plannedId = e.Id;
      }
    }

    Test.startTest();
    Database.executeBatch(new AttendanceRiskBatch(), 200);
    Test.stopTest();

    Map<Id, Enrollment__c> updated = new Map<Id, Enrollment__c>(
      [
        SELECT Id, Status__c
        FROM Enrollment__c
        WHERE Id IN :new Set<Id>{ lowId, goodId, plannedId }
      ]
    );

    Assert.areEqual(
      'At_Risk',
      updated.get(lowId).Status__c,
      'Below 80% attendance in Running cohort should be At_Risk'
    );
    Assert.areEqual(
      'Active',
      updated.get(goodId).Status__c,
      '80% attendance should remain Active'
    );
    Assert.areEqual(
      'Active',
      updated.get(plannedId).Status__c,
      'Non-running cohort should not be updated'
    );
  }

  @isTest
  static void shouldHandleBulkEnrollmentsInAttendanceRiskBatch() {
    Cohort__c runningCohort = [
      SELECT Id
      FROM Cohort__c
      WHERE Name = 'Running Cohort'
      LIMIT 1
    ];
    List<Enrollment__c> bulkEnrollments = new List<Enrollment__c>();
    for (Integer i = 0; i < 205; i++) {
      bulkEnrollments.add(
        new Enrollment__c(Cohort__c = runningCohort.Id, Status__c = 'Active')
      );
    }
    insert bulkEnrollments;

    Test.startTest();
    // Apex tests allow only one batch chunk execution, so use a scope large
    // enough to process all 205+ records in a single executeBatch call.
    Database.executeBatch(new AttendanceRiskBatch(), 500);
    Test.stopTest();

    Integer atRiskCount = [
      SELECT COUNT()
      FROM Enrollment__c
      WHERE Id IN :bulkEnrollments AND Status__c = 'At_Risk'
    ];
    Assert.areEqual(
      205,
      atRiskCount,
      'All 205 bulk enrollments with 0/5 attendance should become At_Risk'
    );
  }

  @isTest
  static void shouldScheduleAndExecuteNightlyJob() {
    Test.startTest();
    String jobId = AttendanceRiskScheduler.scheduleNightly();
    new AttendanceRiskScheduler().execute(null);
    Test.stopTest();

    Assert.isNotNull(jobId, 'Scheduled job Id should not be null');
    CronTrigger ct = [
      SELECT Id, CronExpression, State
      FROM CronTrigger
      WHERE Id = :jobId
    ];
    Assert.areEqual(
      AttendanceRiskScheduler.CRON_NIGHTLY_0100,
      ct.CronExpression
    );
  }

  @isTest
  static void shouldFlagPublicHolidaySessionOnSuccessCallout() {
    Cohort__c cohort = [
      SELECT Id
      FROM Cohort__c
      WHERE Name = 'Running Cohort'
      LIMIT 1
    ];
    Session__c holidaySession = new Session__c(
      Cohort__c = cohort.Id,
      Session_Date__c = Date.newInstance(2026, 12, 25),
      Day__c = 99,
      Track__c = TEST_TRACK
    );

    Test.setMock(HttpCalloutMock.class, new NagerSuccessMock());
    Test.startTest();
    insert holidaySession;
    Test.stopTest();

    Session__c saved = [
      SELECT Id, Is_Public_Holiday__c
      FROM Session__c
      WHERE Id = :holidaySession.Id
    ];
    Assert.isTrue(
      saved.Is_Public_Holiday__c,
      'Matching public holiday date should set Is_Public_Holiday__c = true'
    );
  }

  @isTest
  static void shouldHandleErrorResponseFromPublicHolidayCallout() {
    Cohort__c cohort = [
      SELECT Id
      FROM Cohort__c
      WHERE Name = 'Running Cohort'
      LIMIT 1
    ];
    Session__c normalSession = new Session__c(
      Cohort__c = cohort.Id,
      Session_Date__c = Date.newInstance(2026, 12, 25),
      Day__c = 100,
      Track__c = TEST_TRACK
    );

    Test.setMock(HttpCalloutMock.class, new NagerErrorMock());
    Test.startTest();
    insert normalSession;
    Test.stopTest();

    Session__c saved = [
      SELECT Id, Is_Public_Holiday__c
      FROM Session__c
      WHERE Id = :normalSession.Id
    ];
    Assert.isFalse(
      saved.Is_Public_Holiday__c,
      'Error callout response should leave Is_Public_Holiday__c false without throwing'
    );
  }

  @isTest
  static void shouldReturnProgressMarkNextSessionAndSupportInvocable() {
    Enrollment__c enr = [
      SELECT Id
      FROM Enrollment__c
      WHERE Cohort__r.Name = 'Running Cohort'
      LIMIT 1
    ];

    Schema.DescribeFieldResult milestoneDesc = Milestone_Result__c.Milestone__c.getDescribe();
    List<Schema.PicklistEntry> picklistVals = milestoneDesc.getPicklistValues();
    if (!picklistVals.isEmpty()) {
      insert new Milestone_Result__c(
        Enrollment__c = enr.Id,
        Milestone__c = picklistVals[0].getValue(),
        Score__c = 85,
        Retake__c = false
      );
    }

    Test.startTest();
    EnrollmentProgressController.EnrollmentProgressDTO progress = EnrollmentProgressController.getEnrollmentProgress(
      enr.Id
    );
    String msg = EnrollmentProgressController.markNextSessionAttended(enr.Id);

    EnrollmentProgressController.InvocableRequest validReq = new EnrollmentProgressController.InvocableRequest();
    validReq.enrollmentId = enr.Id;

    EnrollmentProgressController.InvocableRequest nullReq = new EnrollmentProgressController.InvocableRequest();
    nullReq.enrollmentId = null;

    List<EnrollmentProgressController.InvocableResponse> invocableResp = EnrollmentProgressController.getEnrollmentStatus(
      new List<EnrollmentProgressController.InvocableRequest>{
        validReq,
        nullReq
      }
    );
    Test.stopTest();

    Assert.areEqual(enr.Id, progress.enrollmentId);
    Assert.isTrue(String.isNotBlank(msg));
    Assert.areEqual(2, invocableResp.size());
    Assert.isNotNull(invocableResp[0].milestoneSummary);
    Assert.areEqual('Unknown', invocableResp[1].status);
  }

  @isTest
  static void shouldHandleHolidayQueueableEdgeCases() {
    Cohort__c cohort = [
      SELECT Id
      FROM Cohort__c
      WHERE Name = 'Running Cohort'
      LIMIT 1
    ];
    Session__c noDateSession = new Session__c(
      Cohort__c = cohort.Id,
      Day__c = 201,
      Track__c = TEST_TRACK
    );
    insert noDateSession;

    Test.startTest();
    new HolidaySessionQueueable(null).execute(null);
    new HolidaySessionQueueable(new Set<Id>()).execute(null);
    new HolidaySessionQueueable(new Set<Id>{ noDateSession.Id }).execute(null);
    Test.stopTest();
  }

  @isTest
  static void shouldHandleAttendanceRiskBatchEdgeCases() {
    AttendanceRiskBatch batch = new AttendanceRiskBatch();
    Enrollment__c runningEnr = [
      SELECT Id, Status__c, Cohort__c
      FROM Enrollment__c
      WHERE Cohort__r.Name = 'Running Cohort'
      LIMIT 1
    ];
    runningEnr.Cohort__c = null;

    Test.startTest();
    batch.execute(null, null);
    batch.execute(null, new List<Enrollment__c>());
    batch.execute(null, new List<Enrollment__c>{ runningEnr });

    Cohort__c emptyCohort = new Cohort__c(
      Name = 'No Sessions Cohort',
      Status__c = 'Running',
      Start_Date__c = Date.today().addDays(-5)
    );
    insert emptyCohort;
    Enrollment__c emptyEnr = new Enrollment__c(
      Cohort__c = emptyCohort.Id,
      Status__c = 'Active'
    );
    insert emptyEnr;
    batch.execute(null, new List<Enrollment__c>{ emptyEnr });

    Enrollment__c realRunningEnr = [
      SELECT Id, Status__c, Cohort__c
      FROM Enrollment__c
      WHERE Cohort__r.Name = 'Running Cohort'
      LIMIT 1
    ];
    Enrollment__c realPlannedEnr = [
      SELECT Id, Status__c, Cohort__c
      FROM Enrollment__c
      WHERE Cohort__r.Name = 'Planned Cohort'
      LIMIT 1
    ];
    batch.execute(
      null,
      new List<Enrollment__c>{ realRunningEnr, realPlannedEnr }
    );
    Test.stopTest();
  }

  @isTest
  static void shouldHandleProgressControllerEdgeCases() {
    Enrollment__c plannedEnr = [
      SELECT Id, Cohort__c
      FROM Enrollment__c
      WHERE Cohort__r.Name = 'Planned Cohort'
      LIMIT 1
    ];
    Enrollment__c tempEnr = new Enrollment__c(
      Cohort__c = plannedEnr.Cohort__c,
      Status__c = 'Active'
    );
    insert tempEnr;
    Id missingEnrollmentId = tempEnr.Id;
    delete tempEnr;

    Boolean nullGetThrew = false;
    try {
      EnrollmentProgressController.getEnrollmentProgress(null);
    } catch (Exception ex) {
      nullGetThrew = true;
    }
    Assert.isTrue(
      nullGetThrew,
      'getEnrollmentProgress with null Id should throw'
    );

    Boolean missingGetThrew = false;
    try {
      EnrollmentProgressController.getEnrollmentProgress(missingEnrollmentId);
    } catch (Exception ex) {
      missingGetThrew = true;
    }
    Assert.isTrue(
      missingGetThrew,
      'getEnrollmentProgress for a missing Enrollment should throw'
    );

    Boolean nullMarkThrew = false;
    try {
      EnrollmentProgressController.markNextSessionAttended(null);
    } catch (Exception ex) {
      nullMarkThrew = true;
    }
    Assert.isTrue(
      nullMarkThrew,
      'markNextSessionAttended with null Id should throw'
    );

    Boolean missingMarkThrew = false;
    try {
      EnrollmentProgressController.markNextSessionAttended(missingEnrollmentId);
    } catch (Exception ex) {
      missingMarkThrew = true;
    }
    Assert.isTrue(
      missingMarkThrew,
      'markNextSessionAttended for a missing Enrollment should throw'
    );

    Test.startTest();
    EnrollmentProgressController.EnrollmentProgressDTO plannedProgress = EnrollmentProgressController.getEnrollmentProgress(
      plannedEnr.Id
    );
    Assert.isFalse(
      plannedProgress.hasNextSession,
      'Planned cohort with no sessions has no next session'
    );
    Assert.areEqual(
      0,
      plannedProgress.attendancePercentage,
      'No held sessions yields 0% attendance'
    );
    Assert.areEqual(
      'No remaining session',
      plannedProgress.nextSessionLabel,
      'Next session label should fall back when none remains'
    );

    Cohort__c cohort = new Cohort__c(
      Name = 'Progress Cohort',
      Status__c = 'Running',
      Start_Date__c = Date.today()
    );
    insert cohort;
    Session__c session = new Session__c(
      Cohort__c = cohort.Id,
      Day__c = 1,
      Track__c = TEST_TRACK
    );
    insert session;
    Enrollment__c enr = new Enrollment__c(
      Cohort__c = cohort.Id,
      Status__c = 'Active'
    );
    insert enr;
    insert new Attendance__c(
      Enrollment__c = enr.Id,
      Session__c = session.Id,
      Present__c = false
    );

    String markedMsg = EnrollmentProgressController.markNextSessionAttended(
      enr.Id
    );
    Assert.isTrue(
      markedMsg.contains('as attended'),
      'Existing false attendance should be updated to present'
    );

    Boolean allAttendedThrew = false;
    try {
      EnrollmentProgressController.markNextSessionAttended(enr.Id);
    } catch (Exception ex) {
      allAttendedThrew = true;
    }
    Assert.isTrue(
      allAttendedThrew,
      'Marking attendance when all sessions are attended should throw'
    );
    Test.stopTest();
  }
}
