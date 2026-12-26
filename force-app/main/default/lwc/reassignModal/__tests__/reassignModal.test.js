import { createElement } from "lwc";
import ReassignModal from "c/reassignModal";
import getCandidates from "@salesforce/apex/DispatcherBoardController.getCandidates";
import assignTechnician from "@salesforce/apex/DispatcherBoardController.assignTechnician";

jest.mock(
  "@salesforce/apex/DispatcherBoardController.getCandidates",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/DispatcherBoardController.assignTechnician",
  () => ({ default: jest.fn() }),
  {
    virtual: true
  }
);

const REQUEST = {
  id: "a01",
  name: "SR-00001",
  priority: "High",
  category: "AC Repair",
  territoryName: "North"
};
const FREE = {
  technicianId: "t1",
  name: "Asha",
  openJobs: 1,
  maxJobs: 5,
  level: 3,
  hasSkill: true,
  hasCapacity: true,
  inTerritory: true
};
const FULL = {
  ...FREE,
  technicianId: "t2",
  name: "Ravi",
  openJobs: 5,
  hasCapacity: false
};

const flush = () => new Promise(process.nextTick);

async function create() {
  const element = createElement("c-reassign-modal", { is: ReassignModal });
  element.request = REQUEST;
  document.body.appendChild(element);
  await flush();
  return element;
}

async function change(element, selector, detail) {
  element.shadowRoot
    .querySelector(selector)
    .dispatchEvent(new CustomEvent("change", { detail }));
  await flush();
}

const saveButton = (element) =>
  element.shadowRoot.querySelector('[data-id="save"]');

describe("c-reassign-modal", () => {
  beforeEach(() => {
    getCandidates.mockResolvedValue([FREE, FULL]);
    assignTechnician.mockResolvedValue(undefined);
  });

  afterEach(() => {
    document.body.replaceChildren();
    jest.clearAllMocks();
  });

  it("lists candidates and saves the choice", async () => {
    const element = await create();
    expect(getCandidates).toHaveBeenCalledWith({ requestId: "a01" });
    expect(
      element.shadowRoot.querySelector("lightning-combobox").options[0].label
    ).toBe("Asha (skill level 3, 1 of 5 jobs)");
    expect(saveButton(element).disabled).toBe(true);

    await change(element, "lightning-combobox", { value: "t1" });
    await change(element, "lightning-textarea", { value: "Customer asked" });
    expect(saveButton(element).disabled).toBe(false);
    saveButton(element).click();
    await flush();

    expect(assignTechnician).toHaveBeenCalledWith({
      requestId: "a01",
      technicianId: "t1",
      reason: "Customer asked",
      allowOverCapacity: false
    });
    expect(element.closeModal).toHaveBeenCalledWith({ technicianName: "Asha" });
  });

  it("needs an override for a full technician", async () => {
    const element = await create();
    await change(element, "lightning-combobox", { value: "t2" });
    await change(element, "lightning-textarea", { value: "Urgent" });
    expect(saveButton(element).disabled).toBe(true);

    await change(element, "lightning-input", { checked: true });
    expect(saveButton(element).disabled).toBe(false);
  });

  it("stays open and shows the message when saving fails", async () => {
    assignTechnician.mockRejectedValue({
      body: { message: "Choose an active technician." }
    });
    const element = await create();
    await change(element, "lightning-combobox", { value: "t1" });
    await change(element, "lightning-textarea", { value: "Try" });
    saveButton(element).click();
    await flush();

    expect(element.closeModal).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "Choose an active technician."
    );
    expect(saveButton(element).disabled).toBe(false);
  });

  it("shows a message when candidates cannot load", async () => {
    getCandidates.mockRejectedValue({});
    const element = await create();
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "Something went wrong. Try again."
    );
  });
});
