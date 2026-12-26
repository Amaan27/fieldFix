import { LightningElement, api } from "lwc";

const SLA_ICONS = {
  "On Track": "utility:success",
  "At Risk": "utility:warning",
  Breached: "utility:error"
};

const COLUMNS = [
  {
    label: "Request",
    fieldName: "url",
    type: "url",
    typeAttributes: { label: { fieldName: "name" } },
    initialWidth: 110
  },
  {
    label: "SLA",
    fieldName: "slaStatus",
    initialWidth: 110,
    cellAttributes: { iconName: { fieldName: "slaIcon" } }
  },
  {
    label: "SLA due",
    fieldName: "slaDue",
    type: "date",
    initialWidth: 140,
    typeAttributes: {
      month: "short",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit"
    }
  },
  { label: "Priority", fieldName: "priority", initialWidth: 85 },
  { label: "Category", fieldName: "category", initialWidth: 110 },
  { label: "Account", fieldName: "accountName" },
  { label: "Status", fieldName: "status", initialWidth: 100 },
  {
    label: "Technician",
    fieldName: "technicianLabel",
    initialWidth: 200,
    wrapText: true
  },
  {
    type: "button",
    initialWidth: 110,
    typeAttributes: {
      label: { fieldName: "actionLabel" },
      name: "assign",
      variant: "neutral"
    }
  }
];

/** Shows requests. Fires "assignrequest" with the chosen request and leaves the work to the parent. */
export default class RequestList extends LightningElement {
  @api requests = [];
  @api attentionOnly = false;
  @api loading = false;

  columns = COLUMNS;

  get hasRequests() {
    return this.requests.length > 0;
  }

  get heading() {
    const title = this.attentionOnly ? "Needs attention" : "Open requests";
    return this.loading ? title : `${title} (${this.requests.length})`;
  }

  get emptyMessage() {
    return this.attentionOnly
      ? "Nothing needs attention. Every open request is assigned and on track."
      : "There are no open requests.";
  }

  get rows() {
    return this.requests.map((request) => ({
      ...request,
      url: `/lightning/r/Service_Request__c/${request.id}/view`,
      slaIcon: SLA_ICONS[request.slaStatus],
      technicianLabel:
        request.technicianName ?? request.reason ?? "Not assigned",
      actionLabel: request.technicianId ? "Reassign" : "Assign"
    }));
  }

  handleRowAction(event) {
    const { id } = event.detail.row;
    const request = this.requests.find((item) => item.id === id);
    this.dispatchEvent(
      new CustomEvent("assignrequest", { detail: { request } })
    );
  }
}
