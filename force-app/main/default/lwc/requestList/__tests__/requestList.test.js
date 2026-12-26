import { createElement } from "lwc";
import RequestList from "c/requestList";

const REQUESTS = [
  {
    id: "a01",
    name: "SR-00001",
    slaStatus: "Breached",
    technicianId: "t1",
    technicianName: "Asha"
  },
  {
    id: "a02",
    name: "SR-00002",
    slaStatus: "On Track",
    reason: "Not assigned: no technician"
  }
];

function create(props) {
  const element = createElement("c-request-list", { is: RequestList });
  Object.assign(element, props);
  document.body.appendChild(element);
  return element;
}

describe("c-request-list", () => {
  afterEach(() => {
    document.body.replaceChildren();
  });

  it("prepares rows for assigned and unassigned requests", () => {
    const table = create({ requests: REQUESTS }).shadowRoot.querySelector(
      "lightning-datatable"
    );
    expect(table.data).toHaveLength(2);
    expect(table.data[0]).toMatchObject({
      technicianLabel: "Asha",
      actionLabel: "Reassign",
      slaIcon: "utility:error",
      url: "/lightning/r/Service_Request__c/a01/view"
    });
    expect(table.data[1]).toMatchObject({
      technicianLabel: "Not assigned: no technician",
      actionLabel: "Assign"
    });
  });

  it("sends the original request to the parent", () => {
    const element = create({ requests: REQUESTS });
    const handler = jest.fn();
    element.addEventListener("assignrequest", handler);
    element.shadowRoot.querySelector("lightning-datatable").dispatchEvent(
      new CustomEvent("rowaction", {
        detail: { row: { id: "a02" }, action: { name: "assign" } }
      })
    );
    expect(handler).toHaveBeenCalledTimes(1);
    expect(handler.mock.calls[0][0].detail.request).toEqual(REQUESTS[1]);
  });

  it("shows a message when there is nothing to do", () => {
    const element = create({ requests: [], attentionOnly: true });
    expect(element.shadowRoot.querySelector("lightning-datatable")).toBeNull();
    expect(
      element.shadowRoot.querySelector('[data-id="empty"]').textContent
    ).toContain("Nothing needs attention");
  });

  it("shows a spinner while loading", () => {
    const element = create({ requests: [], loading: true });
    expect(
      element.shadowRoot.querySelector("lightning-spinner")
    ).not.toBeNull();
    expect(element.shadowRoot.querySelector('[data-id="empty"]')).toBeNull();
  });
});
