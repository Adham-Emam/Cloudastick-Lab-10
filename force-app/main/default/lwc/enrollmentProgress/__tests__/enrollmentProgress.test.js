import { createElement } from "lwc";
import { registerApexTestWireAdapter } from "@salesforce/sfdx-lwc-jest";
import { refreshApex } from "@salesforce/apex";
import EnrollmentProgress from "c/enrollmentProgress";
import getEnrollmentProgress from "@salesforce/apex/EnrollmentProgressController.getEnrollmentProgress";
import markNextSessionAttended from "@salesforce/apex/EnrollmentProgressController.markNextSessionAttended";

jest.mock(
  "@salesforce/apex/EnrollmentProgressController.markNextSessionAttended",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex",
  () => ({ refreshApex: jest.fn(() => Promise.resolve()) }),
  {
    virtual: true
  }
);

const getEnrollmentProgressAdapter = registerApexTestWireAdapter(
  getEnrollmentProgress
);

const flushPromises = () => Promise.resolve();

const waitForRender = async () => {
  await flushPromises();
  await flushPromises();
  await flushPromises();
};

const sampleProgress = {
  enrollmentId: "a03000000000001AAA",
  enrollmentName: "Test Enrollment",
  status: "Active",
  attendancePercentage: 66.7,
  attendedCount: 2,
  heldSessionCount: 3,
  hasNextSession: true,
  nextSessionLabel: "Day 4 (2026-12-20)",
  milestones: [
    {
      milestone: "Milestone_1",
      latestScore: 90,
      passed: true,
      statusLabel: "Pass",
      attemptCount: 1
    }
  ]
};

const createComponent = async (recordId = "a03000000000001AAA") => {
  const element = createElement("c-enrollment-progress", {
    is: EnrollmentProgress
  });
  if (recordId !== null) {
    element.recordId = recordId;
  }
  document.body.appendChild(element);
  await waitForRender();
  return element;
};

const renderedText = (element) =>
  element.shadowRoot.querySelector(".slds-p-around_medium").textContent;

describe("c-enrollment-progress", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("renders wired progress data, attendance summary, and milestones", async () => {
    const element = await createComponent();

    getEnrollmentProgressAdapter.emit(sampleProgress);
    await waitForRender();

    const card = element.shadowRoot.querySelector("lightning-card");
    expect(card).not.toBeNull();
    const text = renderedText(element);
    expect(text).toContain("66.7% (2/3 sessions held)");
    expect(text).toContain("Day 4 (2026-12-20)");
    expect(text).toContain("Milestone_1");
    expect(text).toContain("90%");
    expect(text).toContain("Pass");

    const button = element.shadowRoot.querySelector("lightning-button");
    expect(button.disabled).toBe(false);
  });

  it("shows empty state when there are no milestones", async () => {
    const element = await createComponent();

    getEnrollmentProgressAdapter.emit({
      ...sampleProgress,
      milestones: []
    });
    await waitForRender();

    expect(renderedText(element)).toContain(
      "No milestone results recorded yet."
    );
    expect(element.shadowRoot.querySelector("table")).toBeNull();
  });

  it("disables mark attended button when there is no next session", async () => {
    const element = await createComponent();

    getEnrollmentProgressAdapter.emit({
      ...sampleProgress,
      hasNextSession: false,
      nextSessionLabel: "No remaining session"
    });
    await waitForRender();

    const button = element.shadowRoot.querySelector("lightning-button");
    expect(button.disabled).toBe(true);
    expect(renderedText(element)).toContain("No remaining session");
  });

  it("renders wired error messages from body message and body array", async () => {
    const element = await createComponent();

    getEnrollmentProgressAdapter.error({ message: "Apex error from wire" });
    await waitForRender();
    expect(renderedText(element)).toContain("Apex error from wire");

    getEnrollmentProgressAdapter.error([{ message: "Wire array error" }]);
    await waitForRender();
    expect(renderedText(element)).toContain("Wire array error");
  });

  it("marks next session attended, refreshes the wire, and shows success toast", async () => {
    markNextSessionAttended.mockResolvedValue("Marked Day 4 as attended.");
    const element = await createComponent();
    const toastHandler = jest.fn();
    element.addEventListener("lightning__showtoast", toastHandler);

    getEnrollmentProgressAdapter.emit(sampleProgress);
    await waitForRender();

    const button = element.shadowRoot.querySelector("lightning-button");
    button.click();
    await waitForRender();

    expect(markNextSessionAttended).toHaveBeenCalledWith({
      enrollmentId: "a03000000000001AAA"
    });
    expect(refreshApex).toHaveBeenCalled();
    expect(toastHandler).toHaveBeenCalledTimes(1);
    expect(toastHandler.mock.calls[0][0].detail).toEqual(
      expect.objectContaining({
        title: "Attendance Updated",
        message: "Marked Day 4 as attended.",
        variant: "success"
      })
    );
  });

  it("uses default success message when Apex returns a blank value", async () => {
    markNextSessionAttended.mockResolvedValue("");
    const element = await createComponent();
    const toastHandler = jest.fn();
    element.addEventListener("lightning__showtoast", toastHandler);

    getEnrollmentProgressAdapter.emit(sampleProgress);
    await waitForRender();

    element.shadowRoot.querySelector("lightning-button").click();
    await waitForRender();

    expect(toastHandler.mock.calls[0][0].detail.message).toBe(
      "Next session marked as attended."
    );
  });

  it("does nothing when recordId is missing", async () => {
    const element = await createComponent(null);
    getEnrollmentProgressAdapter.emit(sampleProgress);
    await waitForRender();

    element.shadowRoot.querySelector("lightning-button").click();
    await waitForRender();

    expect(markNextSessionAttended).not.toHaveBeenCalled();
  });

  it("dispatches an error toast for array body, string, message, and null errors", async () => {
    const element = await createComponent();
    const toastHandler = jest.fn();
    element.addEventListener("lightning__showtoast", toastHandler);
    getEnrollmentProgressAdapter.emit(sampleProgress);
    await waitForRender();

    const button = element.shadowRoot.querySelector("lightning-button");

    markNextSessionAttended.mockRejectedValueOnce({
      body: [{ message: "Unable to mark attendance" }]
    });
    button.click();
    await waitForRender();
    expect(toastHandler.mock.calls[0][0].detail.message).toBe(
      "Unable to mark attendance"
    );

    markNextSessionAttended.mockRejectedValueOnce("plain string failure");
    button.click();
    await waitForRender();
    expect(toastHandler.mock.calls[1][0].detail.message).toBe(
      "plain string failure"
    );

    markNextSessionAttended.mockRejectedValueOnce({
      message: "fallback error message"
    });
    button.click();
    await waitForRender();
    expect(toastHandler.mock.calls[2][0].detail.message).toBe(
      "fallback error message"
    );

    markNextSessionAttended.mockRejectedValueOnce(null);
    button.click();
    await waitForRender();
    expect(toastHandler.mock.calls[3][0].detail.message).toBe(
      "An unexpected error occurred."
    );
  });
});
