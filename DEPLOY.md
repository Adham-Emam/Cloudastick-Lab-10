# Cloudastick - Part 2: Data Model

Salesforce DX metadata in `force-app/main/default/`. **Verified deploying successfully** to the `cloudastick` org (API v68.0).

## What is source-controlled & auto-deployed

**Custom Objects** (`force-app/main/default/objects/`):
- `Cohort__c` — nameField + `Start_Date__c` (date, req), `End_Date__c` (date), `Status__c` (picklist → `Cohort_Status`, req), `Capacity__c` (number)
- `Session__c` — **Master-Detail → Cohort__c** (`Sessions` rel), `Track__c` (picklist → `Track`, req), `Day__c` (number), `Session_Date__c` (date), `Instructor__c` (lookup User)
- `Enrollment__c` — **Lookup → Cohort__c** (required, restrict delete; NOT master-detail so Enrollment keeps own sharing `ReadWrite`), `Associate__c` (lookup Contact), `Mentor__c` (lookup User), `Status__c` (picklist → `Enrollment_Status`, req), `At_Risk_Reason__c` (long text), `Mentor_Notes__c` (long text), `Days_in_Program__c` (**formula** `TODAY() - Cohort__r.Start_Date__c`)
- `Milestone_Result__c` — **Master-Detail → Enrollment__c** (`Milestone_Results` rel), `Milestone__c` (picklist → `Milestone`, req), `Score__c` (percent, req), `Retake__c` (checkbox), `Passed__c` (**formula checkbox** `Score__c >= 0.8`)
- `Attendance__c` — **Junction**: Master-Detail → Session__c (`Attendance_Sessions`) + Master-Detail → Enrollment__c (`Enrollment_Attendances`), `Present__c` (checkbox)

**Global Value Sets** (`force-app/main/default/globalValueSets/`):
- `Track` — `00 Ecosystem`, `01 Admin`, `02 Developer`, `03 Consultant`, `Capstone` (reused by `Session__c.Track__c`) ← *A Global Value Set for Track, reused by Session__c.Track__c*
- `Cohort_Status` — Planned / Running / Graduated
- `Enrollment_Status` — Active / At Risk / Graduated / Withdrawn
- `Milestone` — 1–6

**Formulas (deployed):**
- `Milestone_Result__c.Passed__c` (Checkbox) `Score__c >= 0.8`
- `Enrollment__c.Days_in_Program__c` (Number) `TODAY() - Cohort__r.Start_Date__c`

## Deploy
```bash
sf org login web -a cloudastick
sf project deploy start --manifest build/package.xml
```

## Roll-Up Summary fields (auto-deployed ✓)

Source-format `<type>Summary</type>` fields in `objects/<Obj>/fields/`, included in `build/package.xml` (details in `docs/PART2_ROLLUPS.md`):

| Object | Field | Label | Type | Child foreign key | Filter |
|--------|-------|-------|------|-------------------|--------|
| Cohort__c | Sessions__c | Sessions | COUNT | Session__c.Cohort__c | — |
| Enrollment__c | Milestones_Taken__c | Milestones Taken | COUNT | Milestone_Result__c.Enrollment__c | — |
| Enrollment__c | Lowest_Score__c | Lowest Score | MIN | Milestone_Result__c.Enrollment__c | summarizedField=Milestone_Result__c.Score__c |
| Enrollment__c | Sessions_Attended__c | Sessions Attended | COUNT | Attendance__c.Enrollment__c | Attendance__c.Present__c = true |

## Schema Builder screenshot
```bash
sf org open
```
Setup → **Schema Builder** → all 5 objects + relationships are visible → take a screenshot of the finished model.
