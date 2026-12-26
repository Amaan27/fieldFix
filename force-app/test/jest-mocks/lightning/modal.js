import { LightningElement, api } from "lwc";

/** Stand-in for lightning/modal, which sfdx-lwc-jest does not ship. */
export default class LightningModal extends LightningElement {
  static open = jest.fn();
  @api closeModal = jest.fn();

  close(result) {
    this.closeModal(result);
  }
}
