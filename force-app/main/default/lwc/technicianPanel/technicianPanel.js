import { LightningElement, api } from "lwc";

/** Shows each technician's open jobs against their maximum. Display only. */
export default class TechnicianPanel extends LightningElement {
  @api technicians = [];

  get hasTechnicians() {
    return this.technicians.length > 0;
  }

  get rows() {
    return this.technicians.map((technician) => {
      const { openJobs, maxJobs } = technician;
      const isFull = openJobs >= maxJobs;
      const percent = isFull ? 100 : Math.round((openJobs / maxJobs) * 100);
      return {
        ...technician,
        isFull,
        percent,
        url: `/lightning/r/Technician__c/${technician.id}/view`,
        load: `${openJobs} of ${maxJobs} jobs${isFull ? ", full" : ""}`,
        ariaLabel: `Workload of ${technician.name}`,
        barStyle: `width: ${percent}%`,
        detail: [technician.territoryName, technician.skills]
          .filter(Boolean)
          .join(" · ")
      };
    });
  }
}
