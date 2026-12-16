# Part 2 — Roll-Up Summary Fields

Roll-up summaries **are** source-deployed. They use Salesforce source format
`<type>Summary</type>` + `<summaryOperation>` + `<summaryForeignKey>` (child object.foreign key),
stored as separate `.field-meta.xml` files under `objects/<Obj>/fields/`.

## Files
| Field | Location | Type | Foreign Key | Filter |
|-------|----------|------|-------------|--------|
| `Cohort__c.Sessions__c` "Sessions" | `objects/Cohort__c/fields/Sessions__c.field-meta.xml` | COUNT | `Session__c.Cohort__c` | — |
| `Enrollment__c.Milestones_Taken__c` "Milestones Taken" | `objects/Enrollment__c/fields/Milestones_Taken__c.field-meta.xml` | COUNT | `Milestone_Result__c.Enrollment__c` | — |
| `Enrollment__c.Lowest_Score__c` "Lowest Score" | `objects/Enrollment__c/fields/Lowest_Score__c.field-meta.xml` | MIN | `Milestone_Result__c.Enrollment__c` | `summarizedField=Milestone_Result__c.Score__c` |
| `Enrollment__c.Sessions_Attended__c` "Sessions Attended" | `objects/Enrollment__c/fields/Sessions_Attended__c.field-meta.xml` | COUNT | `Attendance__c.Enrollment__c` | `Present__c=true` |

## Example
```xml
<CustomField xmlns="http://soap.sforce.com/2006/04/metadata">
    <fullName>Sessions_Attended__c</fullName>
    <label>Sessions Attended</label>
    <type>Summary</type>
    <summaryOperation>COUNT</summaryOperation>
    <summaryForeignKey>Attendance__c.Enrollment__c</summaryForeignKey>
    <summaryFilterItems>
        <field>Attendance__c.Present__c</field>
        <operation>equals</operation>
        <value>true</value>
    </summaryFilterItems>
</CustomField>
```

## Deploy
```bash
sf project deploy start --manifest build/package.xml
```
