public with sharing class AttendanceRiskScheduler implements Schedulable {
  public static final String CRON_NIGHTLY_0100 = '0 0 1 * * ?';

  public void execute(SchedulableContext sc) {
    Database.executeBatch(new AttendanceRiskBatch(), 200);
  }

  public static String scheduleNightly() {
    return System.schedule(
      'Nightly Attendance Risk Batch (01:00)',
      CRON_NIGHTLY_0100,
      new AttendanceRiskScheduler()
    );
  }
}
