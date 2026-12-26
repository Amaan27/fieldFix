import { createElement } from "lwc";
import TechnicianPanel from "c/technicianPanel";

function create(technicians) {
  const element = createElement("c-technician-panel", { is: TechnicianPanel });
  element.technicians = technicians;
  document.body.appendChild(element);
  return element;
}

describe("c-technician-panel", () => {
  afterEach(() => {
    document.body.replaceChildren();
  });

  it("shows workload as text and as a bar", () => {
    const root = create([
      {
        id: "t1",
        name: "Asha",
        openJobs: 1,
        maxJobs: 4,
        territoryName: "North",
        skills: "AC Repair L3"
      }
    ]).shadowRoot;
    expect(root.querySelector('[data-field="load"]').textContent).toBe(
      "1 of 4 jobs"
    );
    expect(
      root.querySelector('[role="progressbar"]').getAttribute("aria-valuenow")
    ).toBe("25");
    expect(root.querySelector("p").textContent).toBe("North · AC Repair L3");
    expect(root.querySelector("lightning-icon")).toBeNull();
  });

  it("marks full technicians, also with a maximum of zero or an override", () => {
    const root = create([
      { id: "t1", name: "A", openJobs: 0, maxJobs: 0 },
      { id: "t2", name: "B", openJobs: 6, maxJobs: 5 }
    ]).shadowRoot;
    const bars = [...root.querySelectorAll('[role="progressbar"]')];
    expect(bars.map((bar) => bar.getAttribute("aria-valuenow"))).toEqual([
      "100",
      "100"
    ]);
    expect(root.querySelectorAll("lightning-icon")).toHaveLength(2);
    expect(
      root.querySelectorAll('[data-field="load"]')[1].textContent
    ).toContain("6 of 5 jobs, full");
  });

  it("shows a message without technicians", () => {
    expect(
      create([]).shadowRoot.querySelector('[data-id="empty"]')
    ).not.toBeNull();
  });
});
