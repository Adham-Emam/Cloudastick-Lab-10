public with sharing class EnrollmentProgressController {
  private static final Decimal PASS_THRESHOLD_PERCENT = 80;

  public class MilestoneSummaryDTO {
    @AuraEnabled
    public String milestone;
    @AuraEnabled
    public Decimal latestScore;
    @AuraEnabled
    public Boolean passed;
    @AuraEnabled
    public String statusLabel;
    @AuraEnabled
    public Integer attemptCount;
  }

  public class EnrollmentProgressDTO {
    @AuraEnabled
    public Id enrollmentId;
    @AuraEnabled
    public String enrollmentName;
    @AuraEnabled
    public String status;
    @AuraEnabled
    public Decimal attendancePercentage;
    @AuraEnabled
    public Integer attendedCount;
    @AuraEnabled
    public Integer heldSessionCount;
    @AuraEnabled
    public Boolean hasNextSession;
    @AuraEnabled
    public String nextSessionLabel;
    @AuraEnabled
    public List<MilestoneSummaryDTO> milestones;
  }

  public class InvocableRequest {
    @InvocableVariable(label='Enrollment Id' required=true)
    public Id enrollmentId;
  }

  public class InvocableResponse {
    @InvocableVariable(label='Enrollment Id')
    public Id enrollmentId;

    @InvocableVariable(label='Status')
    public String status;

    @InvocableVariable(label='Attendance Percentage')
    public Decimal attendancePercentage;

    @InvocableVariable(label='Milestone Summary')
    public String milestoneSummary;
  }

  @AuraEnabled(cacheable=true)
  public static EnrollmentProgressDTO getEnrollmentProgress(Id enrollmentId) {
    if (enrollmentId == null) {
      throw new AuraHandledException('Enrollment Id is required.');
    }

    List<Enrollment__c> enrollments = [
      SELECT Id, Name, Status__c, Cohort__c
      FROM Enrollment__c
      WHERE Id = :enrollmentId
      WITH USER_MODE
      LIMIT 1
    ];

    if (enrollments.isEmpty()) {
      throw new AuraHandledException('Enrollment not found.');
    }

    Enrollment__c enr = enrollments[0];
    EnrollmentProgressDTO dto = new EnrollmentProgressDTO();
    dto.enrollmentId = enr.Id;
    dto.enrollmentName = enr.Name;
    dto.status = enr.Status__c;
    dto.milestones = new List<MilestoneSummaryDTO>();

    List<Session__c> cohortSessions = new List<Session__c>();
    if (enr.Cohort__c != null) {
      cohortSessions = [
        SELECT Id, Name, Session_Date__c
        FROM Session__c
        WHERE Cohort__c = :enr.Cohort__c
        WITH USER_MODE
        ORDER BY Session_Date__c ASC, CreatedDate ASC
      ];
    }

    Set<Id> heldSessionIds = new Set<Id>();
    for (Session__c s : cohortSessions) {
      if (s.Session_Date__c != null && s.Session_Date__c <= Date.today()) {
        heldSessionIds.add(s.Id);
      }
    }

    Set<Id> presentSessionIds = new Set<Id>();
    for (Attendance__c att : [
      SELECT Id, Session__c, Present__c
      FROM Attendance__c
      WHERE Enrollment__c = :enr.Id AND Present__c = TRUE
      WITH USER_MODE
    ]) {
      if (att.Session__c != null) {
        presentSessionIds.add(att.Session__c);
      }
    }

    Integer attendedHeldCount = 0;
    for (Id heldId : heldSessionIds) {
      if (presentSessionIds.contains(heldId)) {
        attendedHeldCount++;
      }
    }

    dto.heldSessionCount = heldSessionIds.size();
    dto.attendedCount = attendedHeldCount;
    dto.attendancePercentage = dto.heldSessionCount > 0
      ? ((Decimal.valueOf(dto.attendedCount) /
          Decimal.valueOf(dto.heldSessionCount)) * 100)
          .setScale(1)
      : 0;

    Session__c nextSession = findNextUnattendedSession(
      cohortSessions,
      presentSessionIds
    );
    dto.hasNextSession = (nextSession != null);
    dto.nextSessionLabel = nextSession != null
      ? nextSession.Name +
        (nextSession.Session_Date__c != null
          ? ' (' + String.valueOf(nextSession.Session_Date__c) + ')'
          : '')
      : 'No remaining session';

    Map<String, List<Milestone_Result__c>> resultsByMilestone = new Map<String, List<Milestone_Result__c>>();
    for (Milestone_Result__c mr : [
      SELECT Id, Milestone__c, Score__c, Retake__c, CreatedDate
      FROM Milestone_Result__c
      WHERE Enrollment__c = :enr.Id
      WITH USER_MODE
      ORDER BY CreatedDate DESC, Id DESC
    ]) {
      String key = String.isNotBlank(mr.Milestone__c)
        ? mr.Milestone__c
        : 'Unspecified';
      if (!resultsByMilestone.containsKey(key)) {
        resultsByMilestone.put(key, new List<Milestone_Result__c>());
      }
      resultsByMilestone.get(key).add(mr);
    }

    for (String milestoneName : resultsByMilestone.keySet()) {
      List<Milestone_Result__c> records = resultsByMilestone.get(milestoneName);
      Milestone_Result__c latest = records[0];
      Decimal normalizedScore = normalizeScorePercent(latest.Score__c);
      Boolean isPass =
        normalizedScore != null &&
        normalizedScore >= PASS_THRESHOLD_PERCENT;

      MilestoneSummaryDTO item = new MilestoneSummaryDTO();
      item.milestone = milestoneName;
      item.latestScore = normalizedScore;
      item.passed = isPass;
      item.statusLabel = isPass ? 'Pass' : 'Fail';
      item.attemptCount = records.size();
      dto.milestones.add(item);
    }

    return dto;
  }

  @AuraEnabled
  public static String markNextSessionAttended(Id enrollmentId) {
    if (enrollmentId == null) {
      throw new AuraHandledException('Enrollment Id is required.');
    }

    List<Enrollment__c> enrollments = [
      SELECT Id, Cohort__c
      FROM Enrollment__c
      WHERE Id = :enrollmentId
      WITH USER_MODE
      LIMIT 1
    ];

    if (enrollments.isEmpty() || enrollments[0].Cohort__c == null) {
      throw new AuraHandledException(
        'Enrollment or associated Cohort not found.'
      );
    }

    Id cohortId = enrollments[0].Cohort__c;
    List<Session__c> cohortSessions = [
      SELECT Id, Name, Session_Date__c
      FROM Session__c
      WHERE Cohort__c = :cohortId
      WITH USER_MODE
      ORDER BY Session_Date__c ASC, CreatedDate ASC
    ];

    Map<Id, Attendance__c> attendanceBySession = new Map<Id, Attendance__c>();
    for (Attendance__c att : [
      SELECT Id, Session__c, Present__c
      FROM Attendance__c
      WHERE Enrollment__c = :enrollmentId
      WITH USER_MODE
    ]) {
      if (att.Session__c != null) {
        attendanceBySession.put(att.Session__c, att);
      }
    }

    Session__c targetSession;
    for (Session__c s : cohortSessions) {
      Attendance__c existing = attendanceBySession.get(s.Id);
      if (existing == null || existing.Present__c != true) {
        targetSession = s;
        break;
      }
    }

    if (targetSession == null) {
      throw new AuraHandledException(
        'All cohort sessions are already marked attended.'
      );
    }

    Attendance__c existingAtt = attendanceBySession.get(targetSession.Id);
    if (existingAtt != null) {
      // Update only fields that are updateable in user mode; the queried
      // master-detail lookup fields are non-updateable.
      Attendance__c attUpdate = new Attendance__c(
        Id = existingAtt.Id,
        Present__c = true
      );
      update as user attUpdate;
    } else {
      Attendance__c newAtt = new Attendance__c(
        Enrollment__c = enrollmentId,
        Session__c = targetSession.Id,
        Present__c = true
      );
      insert as user newAtt;
    }

    return 'Marked ' + targetSession.Name + ' as attended.';
  }

  @InvocableMethod(
    label='Get Enrollment Status'
    description='Returns an associate milestone and attendance summary for an Enrollment record.'
  )
  public static List<InvocableResponse> getEnrollmentStatus(
    List<InvocableRequest> requests
  ) {
    List<InvocableResponse> responses = new List<InvocableResponse>();
    if (requests == null || requests.isEmpty()) {
      return responses;
    }

    for (InvocableRequest req : requests) {
      InvocableResponse resp = new InvocableResponse();
      resp.enrollmentId = req != null ? req.enrollmentId : null;
      if (req == null || req.enrollmentId == null) {
        resp.status = 'Unknown';
        resp.attendancePercentage = 0;
        resp.milestoneSummary = 'No Enrollment Id provided.';
        responses.add(resp);
        continue;
      }

      try {
        EnrollmentProgressDTO prog = getEnrollmentProgress(req.enrollmentId);
        resp.status = prog.status;
        resp.attendancePercentage = prog.attendancePercentage;

        List<String> parts = new List<String>();
        for (MilestoneSummaryDTO m : prog.milestones) {
          String scoreText = m.latestScore != null
            ? String.valueOf(m.latestScore) + '%'
            : 'N/A';
          parts.add(
            m.milestone +
              ': ' +
              scoreText +
              ' (' +
              m.statusLabel +
              ', attempts: ' +
              String.valueOf(m.attemptCount) +
              ')'
          );
        }
        resp.milestoneSummary = parts.isEmpty()
          ? 'No milestone results recorded.'
          : String.join(parts, '; ');
      } catch (Exception ex) {
        resp.status = 'Error';
        resp.attendancePercentage = 0;
        resp.milestoneSummary = ex.getMessage();
      }

      responses.add(resp);
    }

    return responses;
  }

  private static Session__c findNextUnattendedSession(
    List<Session__c> cohortSessions,
    Set<Id> presentSessionIds
  ) {
    for (Session__c s : cohortSessions) {
      if (!presentSessionIds.contains(s.Id)) {
        return s;
      }
    }
    return null;
  }

  private static Decimal normalizeScorePercent(Decimal rawScore) {
    if (rawScore == null) {
      return null;
    }
    // Salesforce percent fields may store 0.85 or 85 depending on entry
    Decimal scaled = (rawScore > 0 &&
      rawScore <= 1)
      ? (rawScore * 100)
      : rawScore;
    return scaled.setScale(1);
  }
}
