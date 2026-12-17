import { LightningElement, api, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getEnrollmentProgress from "@salesforce/apex/EnrollmentProgressController.getEnrollmentProgress";
import markNextSessionAttended from "@salesforce/apex/EnrollmentProgressController.markNextSessionAttended";

export default class EnrollmentProgress extends LightningElement {
  @api recordId;

  wiredProgressResult;
  progressData;
  error;
  isLoading = true;
  isMarkingAttendance = false;

  @wire(getEnrollmentProgress, { enrollmentId: "$recordId" })
  wiredProgress(result) {
    this.wiredProgressResult = result;
    this.isLoading = false;

    if (result.data) {
      this.progressData = result.data;
      this.error = undefined;
    } else if (result.error) {
      this.error = this.extractErrorMessage(result.error);
      this.progressData = undefined;
    }
  }

  get attendanceText() {
    if (!this.progressData) {
      return "0%";
    }
    const pct = this.progressData.attendancePercentage ?? 0;
    const attended = this.progressData.attendedCount ?? 0;
    const held = this.progressData.heldSessionCount ?? 0;
    return `${pct}% (${attended}/${held} sessions held)`;
  }

  get hasMilestones() {
    return (
      this.progressData &&
      Array.isArray(this.progressData.milestones) &&
      this.progressData.milestones.length > 0
    );
  }

  get isMarkAttendedDisabled() {
    return (
      this.isMarkingAttendance ||
      !this.progressData ||
      !this.progressData.hasNextSession
    );
  }

  get nextSessionText() {
    return this.progressData?.nextSessionLabel || "No remaining session";
  }

  async handleMarkAttended() {
    if (!this.recordId || this.isMarkingAttendance) {
      return;
    }

    this.isMarkingAttendance = true;
    try {
      const message = await markNextSessionAttended({
        enrollmentId: this.recordId
      });
      await refreshApex(this.wiredProgressResult);
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Attendance Updated",
          message: message || "Next session marked as attended.",
          variant: "success"
        })
      );
    } catch (err) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Error Marking Attendance",
          message: this.extractErrorMessage(err),
          variant: "error"
        })
      );
    } finally {
      this.isMarkingAttendance = false;
    }
  }

  extractErrorMessage(err) {
    if (!err) {
      return "An unexpected error occurred.";
    }
    if (typeof err === "string") {
      return err;
    }
    if (err.body && typeof err.body.message === "string") {
      return err.body.message;
    }
    if (Array.isArray(err.body) && err.body.length > 0 && err.body[0].message) {
      return err.body[0].message;
    }
    return err.message || "An unexpected error occurred.";
  }
}
