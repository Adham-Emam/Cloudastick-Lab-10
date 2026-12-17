@isTest
private class MilestoneResultTriggerHandlerTest {
  private static final String MILESTONE_VAL = 'Milestone_1';

  @testSetup
  static void setupData() {
    Cohort__c cohort = TestDataFactory.createCohort(
      'Milestone 3 Cohort',
      Date.today(),
      true
    );
    TestDataFactory.createEnrollment(cohort.Id, 'Active', true);
  }

  private static Enrollment__c getBaseEnrollment() {
    return [SELECT Id, Status__c, Cohort__c FROM Enrollment__c LIMIT 1];
  }

  @isTest
  static void shouldKeepEnrollmentActiveOnSinglePass() {
    Enrollment__c enr = getBaseEnrollment();

    Test.startTest();
    Milestone_Result__c passResult = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      85,
      false
    );
    insert passResult;
    Test.stopTest();

    Enrollment__c updated = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Milestone_Result__c insertedResult = [
      SELECT Id, Retake__c, Score__c
      FROM Milestone_Result__c
      WHERE Id = :passResult.Id
    ];
    Assert.areEqual(
      'Active',
      updated.Status__c,
      'Passing score should keep enrollment Active'
    );
    Assert.isFalse(
      insertedResult.Retake__c,
      'First attempt should not have Retake__c checked'
    );
  }

  @isTest
  static void shouldNotMarkAtRiskOnSingleFailWithRetakeAvailable() {
    Enrollment__c enr = getBaseEnrollment();

    Test.startTest();
    Milestone_Result__c failResult = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      65,
      false
    );
    insert failResult;
    Test.stopTest();

    Enrollment__c updated = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areNotEqual(
      'At_Risk',
      updated.Status__c,
      'Single fail with a retake still available should not set At_Risk'
    );
  }

  @isTest
  static void shouldSetRetakeFlagOnSecondAttemptAndAtRiskWhenNoRetakesLeft() {
    Enrollment__c enr = getBaseEnrollment();

    Milestone_Result__c firstAttempt = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      50,
      false
    );
    insert firstAttempt;

    Test.startTest();
    Milestone_Result__c secondAttempt = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      60,
      false
    );
    insert secondAttempt;
    Test.stopTest();

    Milestone_Result__c savedSecond = [
      SELECT Id, Retake__c
      FROM Milestone_Result__c
      WHERE Id = :secondAttempt.Id
    ];
    Enrollment__c updatedEnr = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];

    Assert.isTrue(
      savedSecond.Retake__c,
      'Second attempt must automatically set Retake__c = true'
    );
    Assert.areEqual(
      'At_Risk',
      updatedEnr.Status__c,
      'Failing both attempts with no retakes left must set Status__c to At_Risk'
    );
  }

  @isTest
  static void shouldBlockThirdAttemptForSameMilestoneAndEnrollment() {
    Enrollment__c enr = getBaseEnrollment();

    insert new List<Milestone_Result__c>{
      TestDataFactory.buildResult(enr.Id, MILESTONE_VAL, 50, false),
      TestDataFactory.buildResult(enr.Id, MILESTONE_VAL, 60, false)
    };

    Milestone_Result__c thirdAttempt = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      90,
      false
    );
    Boolean errorThrown = false;
    String errorMessage = '';

    Test.startTest();
    try {
      insert thirdAttempt;
    } catch (DmlException ex) {
      errorThrown = true;
      errorMessage = ex.getMessage();
    }
    Test.stopTest();

    Assert.isTrue(errorThrown, 'Third attempt must throw a DmlException');
    Assert.isTrue(
      errorMessage.contains('two Milestone Result records'),
      'Error message should explain the two-attempt limit, got: ' + errorMessage
    );
  }

  @isTest
  static void shouldRecalculateStatusOnDelete() {
    Enrollment__c enr = getBaseEnrollment();

    Milestone_Result__c failingResult = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      40,
      false
    );
    insert failingResult;

    enr.Status__c = 'At_Risk';
    update enr;

    Test.startTest();
    delete failingResult;
    Test.stopTest();

    Enrollment__c updatedEnr = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areEqual(
      'Active',
      updatedEnr.Status__c,
      'Deleting the failing result should recalculate enrollment back to Active'
    );
  }

  @isTest
  static void shouldHandleBulk200PlusResultsWithinGovernorLimits() {
    Cohort__c cohort = [SELECT Id FROM Cohort__c LIMIT 1];

    List<Enrollment__c> bulkEnrollments = new List<Enrollment__c>();
    for (Integer i = 0; i < 205; i++) {
      bulkEnrollments.add(
        TestDataFactory.createEnrollment(cohort.Id, 'Active', false)
      );
    }
    insert bulkEnrollments;

    Test.startTest();
    List<Milestone_Result__c> bulkResults = TestDataFactory.createBulkResults(
      bulkEnrollments,
      MILESTONE_VAL,
      90,
      true
    );
    Test.stopTest();

    Assert.areEqual(
      205,
      bulkResults.size(),
      'Should insert 205 Milestone_Result__c records'
    );
    Integer updatedActiveCount = [
      SELECT COUNT()
      FROM Enrollment__c
      WHERE Id IN :bulkEnrollments AND Status__c = 'Active'
    ];
    Assert.areEqual(
      205,
      updatedActiveCount,
      'All 205 bulk enrollments should be Active'
    );
  }

  @isTest
  static void shouldRecalculateStatusOnUpdate() {
    Enrollment__c enr = getBaseEnrollment();
    Milestone_Result__c first = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      40,
      false
    );
    Milestone_Result__c second = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      60,
      false
    );
    insert new List<Milestone_Result__c>{ first, second };

    Enrollment__c atRisk = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areEqual(
      'At_Risk',
      atRisk.Status__c,
      'Two failed attempts should set At_Risk'
    );

    Test.startTest();
    Milestone_Result__c secondUpdate = [
      SELECT Id, Score__c
      FROM Milestone_Result__c
      WHERE Id = :second.Id
    ];
    secondUpdate.Score__c = 90;
    update secondUpdate;
    Test.stopTest();

    Enrollment__c updated = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areEqual(
      'Active',
      updated.Status__c,
      'Updating one attempt to a passing score should recalculate to Active'
    );
  }

  @isTest
  static void shouldRecalculateStatusOnUndelete() {
    Enrollment__c enr = getBaseEnrollment();
    Milestone_Result__c first = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      40,
      false
    );
    Milestone_Result__c second = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      60,
      false
    );
    insert new List<Milestone_Result__c>{ first, second };

    Enrollment__c atRisk = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areEqual(
      'At_Risk',
      atRisk.Status__c,
      'Two failed attempts should set At_Risk'
    );

    Test.startTest();
    delete new List<Milestone_Result__c>{ first, second };
    Enrollment__c afterDelete = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areEqual(
      'Active',
      afterDelete.Status__c,
      'Deleting all attempts should return to Active'
    );
    undelete new List<Milestone_Result__c>{ first, second };
    Test.stopTest();

    Enrollment__c afterUndelete = [
      SELECT Id, Status__c
      FROM Enrollment__c
      WHERE Id = :enr.Id
    ];
    Assert.areEqual(
      'At_Risk',
      afterUndelete.Status__c,
      'Restoring two failed attempts should recalculate to At_Risk'
    );
  }

  @isTest
  static void shouldCoverHandlerGuardsAndNoOpPaths() {
    Enrollment__c enr = getBaseEnrollment();
    MilestoneResultTriggerHandler handler = new MilestoneResultTriggerHandler();

    handler.beforeInsert(null);
    handler.beforeInsert(new List<Milestone_Result__c>());
    handler.beforeUpdate(null, null);
    handler.afterInsert(null);
    handler.afterUpdate(null, null);
    handler.afterUpdate(
      new List<Milestone_Result__c>(),
      new Map<Id, Milestone_Result__c>()
    );
    handler.afterDelete(null);
    handler.afterUndelete(null);

    Milestone_Result__c blankResult = new Milestone_Result__c();
    handler.beforeInsert(new List<Milestone_Result__c>{ blankResult });

    Milestone_Result__c result = TestDataFactory.buildResult(
      enr.Id,
      MILESTONE_VAL,
      50,
      false
    );
    insert result;

    handler.afterUpdate(
      new List<Milestone_Result__c>{ result },
      new Map<Id, Milestone_Result__c>()
    );
    Milestone_Result__c unchangedOld = result.clone(true, true);
    handler.afterUpdate(
      new List<Milestone_Result__c>{ result },
      new Map<Id, Milestone_Result__c>{ result.Id => unchangedOld }
    );

    EnrollmentService.recalculateStatus(null);
    EnrollmentService.recalculateStatus(new Set<Id>());
    Enrollment__c withdrawn = TestDataFactory.createEnrollment(
      enr.Cohort__c,
      'Withdrawn',
      true
    );
    EnrollmentService.recalculateStatus(new Set<Id>{ withdrawn.Id });
  }
}
