import { LightningElement, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import { subscribe, unsubscribe, onError } from "lightning/empApi";
import ReassignModal from "c/reassignModal";
import getTerritories from "@salesforce/apex/DispatcherBoardController.getTerritories";
import getSummary from "@salesforce/apex/DispatcherBoardController.getSummary";
import getRequests from "@salesforce/apex/DispatcherBoardController.getRequests";
import getTechnicians from "@salesforce/apex/DispatcherBoardController.getTechnicians";

const CHANNEL = "/event/Dispatch_Board_Event__e";
const REFRESH_DELAY_MS = 1000;

/** Parent of the board. Owns the data, the filters, the live subscription and the toasts. */
export default class DispatcherBoard extends LightningElement {
  territoryId = "";
  attentionOnly = true;
  live = false;

  territoryResult = {};
  summaryResult = {};
  requestsResult = {};
  techniciansResult = {};

  subscription;
  refreshTimer;

  @wire(getTerritories)
  wiredTerritories(result) {
    this.territoryResult = result;
  }

  @wire(getSummary, { territoryId: "$territoryId" })
  wiredSummary(result) {
    this.summaryResult = result;
  }

  @wire(getRequests, {
    territoryId: "$territoryId",
    attentionOnly: "$attentionOnly"
  })
  wiredRequests(result) {
    this.requestsResult = result;
  }

  @wire(getTechnicians, { territoryId: "$territoryId" })
  wiredTechnicians(result) {
    this.techniciansResult = result;
  }

  connectedCallback() {
    onError(() => {
      this.live = false;
    });
    this.connectLive();
  }

  disconnectedCallback() {
    clearTimeout(this.refreshTimer);
    if (this.subscription) {
      unsubscribe(this.subscription, () => {});
      this.subscription = undefined;
    }
  }

  get requests() {
    return this.requestsResult.data ?? [];
  }

  get technicians() {
    return this.techniciansResult.data ?? [];
  }

  get loadingRequests() {
    return !this.requestsResult.data && !this.requestsResult.error;
  }

  get territoryOptions() {
    return [
      { label: "All territories", value: "" },
      ...(this.territoryResult.data ?? [])
    ];
  }

  get liveLabel() {
    return this.live ? "Live updates on" : "Live updates off. Use refresh.";
  }

  get tiles() {
    const summary = this.summaryResult.data ?? {};
    const tile = (key, label, icon, variant) => ({
      key,
      label,
      icon,
      variant,
      value: summary[key] ?? "-"
    });
    return [
      tile("openRequests", "Open requests", "utility:case", ""),
      tile("unassigned", "Unassigned", "utility:user", ""),
      tile("atRisk", "SLA at risk", "utility:warning", "warning"),
      tile("breached", "SLA breached", "utility:error", "error")
    ];
  }

  get errorMessage() {
    const failed = [
      this.territoryResult,
      this.summaryResult,
      this.requestsResult,
      this.techniciansResult
    ].find((result) => result.error);
    return failed
      ? `The board could not load. ${failed.error.body?.message ?? ""}`.trim()
      : undefined;
  }

  handleTerritoryChange(event) {
    this.territoryId = event.detail.value;
  }

  handleAttentionChange(event) {
    this.attentionOnly = event.detail.checked;
  }

  async handleRefresh() {
    await this.refresh();
  }

  async handleAssignRequest(event) {
    const { request } = event.detail;
    const result = await ReassignModal.open({
      size: "medium",
      label: "Assign technician",
      request
    });
    if (result) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Request assigned",
          message: `${request.name} is now with ${result.technicianName}.`,
          variant: "success"
        })
      );
      await this.refresh();
    }
  }

  async connectLive() {
    try {
      const subscription = await subscribe(CHANNEL, -1, () =>
        this.scheduleRefresh()
      );
      if (this.isConnected) {
        this.subscription = subscription;
        this.live = true;
      } else {
        unsubscribe(subscription, () => {});
      }
    } catch {
      this.live = false;
    }
  }

  /** Several events in a short time lead to one refresh. */
  scheduleRefresh() {
    clearTimeout(this.refreshTimer);
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.refreshTimer = setTimeout(() => this.refresh(), REFRESH_DELAY_MS);
  }

  async refresh() {
    const loaded = [
      this.summaryResult,
      this.requestsResult,
      this.techniciansResult
    ].filter((result) => result.data || result.error);
    try {
      await Promise.all(loaded.map((result) => refreshApex(result)));
    } catch (error) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: "Refresh failed",
          message:
            error?.body?.message ?? "Check your connection and try again.",
          variant: "error"
        })
      );
    }
  }
}
