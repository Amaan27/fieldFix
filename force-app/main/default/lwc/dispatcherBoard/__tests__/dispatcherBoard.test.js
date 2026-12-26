import { createElement } from "lwc";
import DispatcherBoard from "c/dispatcherBoard";
import ReassignModal from "c/reassignModal";
import { refreshApex } from "@salesforce/apex";
import { subscribe, unsubscribe } from "lightning/empApi";
import getTerritories from "@salesforce/apex/DispatcherBoardController.getTerritories";
import getSummary from "@salesforce/apex/DispatcherBoardController.getSummary";
import getRequests from "@salesforce/apex/DispatcherBoardController.getRequests";
import getTechnicians from "@salesforce/apex/DispatcherBoardController.getTechnicians";

jest.mock(
  "@salesforce/apex/DispatcherBoardController.getTerritories",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/DispatcherBoardController.getSummary",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/DispatcherBoardController.getRequests",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/DispatcherBoardController.getTechnicians",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex",
  () => ({ refreshApex: jest.fn(() => Promise.resolve()) }),
  { virtual: true }
);
jest.mock(
  "lightning/empApi",
  () => ({
    subscribe: jest.fn(),
    unsubscribe: jest.fn(),
    onError: jest.fn(),
    isEmpEnabled: jest.fn()
  }),
  { virtual: true }
);

const REQUEST = { id: "a01", name: "SR-00001" };
const flush = async () => {
  for (let i = 0; i < 5; i++) {
    // eslint-disable-next-line no-await-in-loop
    await Promise.resolve();
  }
};

async function create() {
  const element = createElement("c-dispatcher-board", { is: DispatcherBoard });
  document.body.appendChild(element);
  getTerritories.emit([{ label: "North", value: "n1" }]);
  getSummary.emit({ openRequests: 7, unassigned: 2, atRisk: 1, breached: 0 });
  getRequests.emit([REQUEST]);
  getTechnicians.emit([{ id: "t1", name: "Asha", openJobs: 1, maxJobs: 5 }]);
  await flush();
  return element;
}

describe("c-dispatcher-board", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    subscribe.mockResolvedValue({ id: "sub" });
  });

  afterEach(() => {
    document.body.replaceChildren();
    jest.clearAllMocks();
    jest.useRealTimers();
  });

  it("passes data to the tiles and child components", async () => {
    const root = (await create()).shadowRoot;
    const tiles = [
      ...root.querySelectorAll("[data-tile] .slds-text-heading_large")
    ].map((tile) => tile.textContent);
    expect(tiles).toEqual(["7", "2", "1", "0"]);
    expect(root.querySelector("c-request-list").requests).toEqual([REQUEST]);
    expect(root.querySelector("c-technician-panel").technicians).toHaveLength(
      1
    );
    expect(root.querySelector("lightning-combobox").options).toHaveLength(2);
  });

  it("filters by territory and attention", async () => {
    const element = await create();
    element.shadowRoot
      .querySelector("lightning-combobox")
      .dispatchEvent(new CustomEvent("change", { detail: { value: "n1" } }));
    element.shadowRoot
      .querySelector("lightning-input")
      .dispatchEvent(new CustomEvent("change", { detail: { checked: false } }));
    await flush();
    expect(getRequests.getLastConfig()).toEqual({
      territoryId: "n1",
      attentionOnly: false
    });
    expect(getTechnicians.getLastConfig()).toEqual({ territoryId: "n1" });
  });

  it("opens the dialog, then shows a toast and refreshes", async () => {
    ReassignModal.open = jest
      .fn()
      .mockResolvedValue({ technicianName: "Asha" });
    const element = await create();
    const toast = jest.fn();
    element.addEventListener("lightning__showtoast", toast);
    element.shadowRoot
      .querySelector("c-request-list")
      .dispatchEvent(
        new CustomEvent("assignrequest", { detail: { request: REQUEST } })
      );
    await flush();
    expect(ReassignModal.open.mock.calls[0][0].request).toEqual(REQUEST);
    expect(toast.mock.calls[0][0].detail.message).toBe(
      "SR-00001 is now with Asha."
    );
    expect(refreshApex).toHaveBeenCalledTimes(3);
  });

  it("does nothing when the dialog is cancelled", async () => {
    ReassignModal.open = jest.fn().mockResolvedValue(undefined);
    const element = await create();
    element.shadowRoot
      .querySelector("c-request-list")
      .dispatchEvent(
        new CustomEvent("assignrequest", { detail: { request: REQUEST } })
      );
    await flush();
    expect(refreshApex).not.toHaveBeenCalled();
  });

  it("turns several live events into one refresh", async () => {
    const element = await create();
    expect(
      element.shadowRoot.querySelector('[data-id="live-status"]').textContent
    ).toBe("Live updates on");
    const [channel, replayId, onEvent] = subscribe.mock.calls[0];
    expect(channel).toBe("/event/Dispatch_Board_Event__e");
    expect(replayId).toBe(-1);
    onEvent();
    onEvent();
    onEvent();
    jest.runAllTimers();
    await flush();
    expect(refreshApex).toHaveBeenCalledTimes(3);
  });

  it("unsubscribes when removed", async () => {
    const element = await create();
    document.body.removeChild(element);
    expect(unsubscribe).toHaveBeenCalledTimes(1);
  });

  it("still works without live updates", async () => {
    subscribe.mockRejectedValue(new Error("no access"));
    const element = await create();
    expect(
      element.shadowRoot.querySelector('[data-id="live-status"]').textContent
    ).toContain("off");
    expect(
      element.shadowRoot.querySelector("c-request-list").requests
    ).toHaveLength(1);
  });

  it("shows an error when data cannot load", async () => {
    const element = await create();
    getRequests.error({ message: "No access" });
    await flush();
    expect(
      element.shadowRoot.querySelector('[role="alert"]').textContent
    ).toContain("No access");
  });

  it("shows a toast when a refresh fails", async () => {
    refreshApex.mockRejectedValueOnce({ body: { message: "Offline" } });
    const element = await create();
    const toast = jest.fn();
    element.addEventListener("lightning__showtoast", toast);
    element.shadowRoot.querySelector("lightning-button-icon").click();
    await flush();
    expect(toast.mock.calls[0][0].detail).toMatchObject({
      variant: "error",
      message: "Offline"
    });
  });
});
