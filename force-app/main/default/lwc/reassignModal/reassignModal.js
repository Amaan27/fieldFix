import { api } from "lwc";
import LightningModal from "lightning/modal";
import getCandidates from "@salesforce/apex/DispatcherBoardController.getCandidates";
import assignTechnician from "@salesforce/apex/DispatcherBoardController.assignTechnician";

/** Dialog that saves the assignment itself, so an error keeps the dispatcher's input on screen. */
export default class ReassignModal extends LightningModal {
  @api request;

  candidates = [];
  technicianId;
  reason = "";
  allowOverCapacity = false;
  loading = true;
  saving = false;
  errorMessage;

  async connectedCallback() {
    try {
      this.candidates = await getCandidates({ requestId: this.request.id });
      if (!this.candidates.length) {
        this.errorMessage = "There is no other active technician to assign.";
      }
    } catch (error) {
      this.errorMessage = this.messageOf(error);
    } finally {
      this.loading = false;
    }
  }

  get heading() {
    return `${this.request.technicianId ? "Reassign" : "Assign"} ${this.request.name}`;
  }

  get requestSummary() {
    const { priority, category, territoryName, technicianName } = this.request;
    const current = technicianName
      ? `Currently with ${technicianName}.`
      : "Not assigned yet.";
    return `${priority} priority, ${category}, ${territoryName ?? "no territory"}. ${current}`;
  }

  get options() {
    return this.candidates.map((candidate) => {
      const facts = [
        candidate.hasSkill
          ? `skill level ${candidate.level}`
          : "no matching skill",
        `${candidate.openJobs} of ${candidate.maxJobs} jobs`
      ];
      if (!candidate.inTerritory) {
        facts.push(
          candidate.territoryName
            ? `works in ${candidate.territoryName}`
            : "no territory"
        );
      }
      return {
        label: `${candidate.name} (${facts.join(", ")})`,
        value: candidate.technicianId
      };
    });
  }

  get selected() {
    return this.candidates.find(
      (candidate) => candidate.technicianId === this.technicianId
    );
  }

  get needsOverride() {
    return this.selected ? !this.selected.hasCapacity : false;
  }

  get saveDisabled() {
    return (
      this.saving ||
      !this.selected ||
      !this.reason.trim() ||
      (this.needsOverride && !this.allowOverCapacity)
    );
  }

  handleTechnicianChange(event) {
    this.technicianId = event.detail.value;
    this.allowOverCapacity = false;
  }

  handleOverrideChange(event) {
    this.allowOverCapacity = event.detail.checked;
  }

  handleReasonChange(event) {
    this.reason = event.detail.value;
  }

  handleCancel() {
    this.close();
  }

  async handleSave() {
    this.saving = true;
    this.errorMessage = undefined;
    try {
      await assignTechnician({
        requestId: this.request.id,
        technicianId: this.technicianId,
        reason: this.reason,
        allowOverCapacity: this.allowOverCapacity
      });
      this.close({ technicianName: this.selected.name });
    } catch (error) {
      this.errorMessage = this.messageOf(error);
    } finally {
      this.saving = false;
    }
  }

  messageOf(error) {
    return error?.body?.message ?? "Something went wrong. Try again.";
  }
}
