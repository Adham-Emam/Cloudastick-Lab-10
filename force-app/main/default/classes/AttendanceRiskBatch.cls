public with sharing class AttendanceRiskBatch implements Database.Batchable<SObject> {
  private static final String RUNNING_COHORT_STATUS = 'Running';
  private static final String ACTIVE_ENROLLMENT_STATUS = 'Active';
  private static final String AT_RISK_ENROLLMENT_STATUS = 'At_Risk';
  private static final Decimal RISK_THRESHOLD_PERCENT = 80;

  public Database.QueryLocator start(Database.BatchableContext bc) {
    return Database.getQueryLocator(
      [
        SELECT Id, Status__c, Cohort__c
        FROM Enrollment__c
        WHERE
          Status__c = :ACTIVE_ENROLLMENT_STATUS
          AND Cohort__c != NULL
          AND Cohort__c IN (
            SELECT Id
            FROM Cohort__c
            WHERE Status__c = :RUNNING_COHORT_STATUS
          )
      ]
    );
  }

  public void execute(Database.BatchableContext bc, List<Enrollment__c> scope) {
    if (scope == null || scope.isEmpty()) {
      return;
    }

    Set<Id> cohortIds = new Set<Id>();
    Set<Id> enrollmentIds = new Set<Id>();
    for (Enrollment__c enr : scope) {
      enrollmentIds.add(enr.Id);
      if (enr.Cohort__c != null) {
        cohortIds.add(enr.Cohort__c);
      }
    }

    if (cohortIds.isEmpty() || enrollmentIds.isEmpty()) {
      return;
    }

    Map<Id, Set<Id>> heldSessionsByCohort = new Map<Id, Set<Id>>();
    Set<Id> heldSessionIds = new Set<Id>();

    for (Session__c sess : [
      SELECT Id, Cohort__c, Session_Date__c
      FROM Session__c
      WHERE Cohort__c IN :cohortIds AND Session_Date__c <= :Date.today()
    ]) {
      if (!heldSessionsByCohort.containsKey(sess.Cohort__c)) {
        heldSessionsByCohort.put(sess.Cohort__c, new Set<Id>());
      }
      heldSessionsByCohort.get(sess.Cohort__c).add(sess.Id);
      heldSessionIds.add(sess.Id);
    }

    if (heldSessionIds.isEmpty()) {
      return;
    }

    Map<Id, Set<Id>> attendedSessionsByEnrollment = new Map<Id, Set<Id>>();
    for (Attendance__c att : [
      SELECT Id, Enrollment__c, Session__c, Present__c
      FROM Attendance__c
      WHERE
        Enrollment__c IN :enrollmentIds
        AND Session__c IN :heldSessionIds
        AND Present__c = TRUE
    ]) {
      if (!attendedSessionsByEnrollment.containsKey(att.Enrollment__c)) {
        attendedSessionsByEnrollment.put(att.Enrollment__c, new Set<Id>());
      }
      attendedSessionsByEnrollment.get(att.Enrollment__c).add(att.Session__c);
    }

    List<Enrollment__c> updatesToRun = new List<Enrollment__c>();
    for (Enrollment__c enr : scope) {
      Set<Id> cohortHeld = heldSessionsByCohort.get(enr.Cohort__c);
      Integer heldCount = cohortHeld != null ? cohortHeld.size() : 0;
      if (heldCount == 0) {
        continue;
      }

      Set<Id> attended = attendedSessionsByEnrollment.get(enr.Id);
      Integer attendedCount = attended != null ? attended.size() : 0;

      Decimal attendancePercent =
        (Decimal.valueOf(attendedCount) / Decimal.valueOf(heldCount)) * 100;

      if (
        attendancePercent < RISK_THRESHOLD_PERCENT &&
        enr.Status__c != AT_RISK_ENROLLMENT_STATUS
      ) {
        enr.Status__c = AT_RISK_ENROLLMENT_STATUS;
        updatesToRun.add(enr);
      }
    }

    if (!updatesToRun.isEmpty()) {
      update updatesToRun;
    }
  }

  public void finish(Database.BatchableContext bc) {
  }
}
