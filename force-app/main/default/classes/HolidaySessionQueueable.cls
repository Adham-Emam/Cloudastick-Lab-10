public with sharing class HolidaySessionQueueable implements Queueable, Database.AllowsCallouts {
  private static final String ENDPOINT_BASE = 'callout:Nager_Public_Holidays/api/v3/PublicHolidays/';
  private static final String COUNTRY_SUFFIX = '/EG';

  private final Set<Id> sessionIds;

  public HolidaySessionQueueable(Set<Id> sessionIds) {
    this.sessionIds = sessionIds != null ? sessionIds : new Set<Id>();
  }

  public void execute(QueueableContext qc) {
    if (sessionIds.isEmpty()) {
      return;
    }

    List<Session__c> sessions = [
      SELECT Id, Session_Date__c, Is_Public_Holiday__c
      FROM Session__c
      WHERE Id IN :sessionIds AND Session_Date__c != NULL
    ];

    if (sessions.isEmpty()) {
      return;
    }

    Set<Integer> distinctYears = new Set<Integer>();
    for (Session__c s : sessions) {
      distinctYears.add(s.Session_Date__c.year());
    }

    Set<Date> holidayDates = new Set<Date>();
    for (Integer yr : distinctYears) {
      holidayDates.addAll(fetchHolidayDates(yr));
    }

    List<Session__c> sessionsToUpdate = new List<Session__c>();
    for (Session__c s : sessions) {
      Boolean matchesHoliday = holidayDates.contains(s.Session_Date__c);
      if (s.Is_Public_Holiday__c != matchesHoliday) {
        s.Is_Public_Holiday__c = matchesHoliday;
        sessionsToUpdate.add(s);
      }
    }

    if (!sessionsToUpdate.isEmpty()) {
      update sessionsToUpdate;
    }
  }

  private Set<Date> fetchHolidayDates(Integer yearValue) {
    Set<Date> dates = new Set<Date>();
    HttpRequest req = new HttpRequest();
    req.setMethod('GET');
    req.setEndpoint(ENDPOINT_BASE + String.valueOf(yearValue) + COUNTRY_SUFFIX);

    try {
      HttpResponse res = new Http().send(req);
      if (res.getStatusCode() != 200 || String.isBlank(res.getBody())) {
        return dates;
      }

      List<Object> items = (List<Object>) JSON.deserializeUntyped(
        res.getBody()
      );
      for (Object itemObj : items) {
        Map<String, Object> itemMap = (Map<String, Object>) itemObj;
        if (itemMap != null && itemMap.containsKey('date')) {
          String dateText = String.valueOf(itemMap.get('date'));
          if (String.isNotBlank(dateText)) {
            dates.add(Date.valueOf(dateText));
          }
        }
      }
    } catch (Exception ex) {
      // Safely return empty set on error so session creation is not blocked
    }

    return dates;
  }
}
