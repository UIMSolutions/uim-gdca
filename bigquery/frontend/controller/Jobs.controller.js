sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.bigquery.controller.Jobs", {
        routeName: "jobs",
        filterPaths: ["sql", "createdBy"],

        async loadData() {
            return { items: await api.get("jobs") };
        },

        onOpen(event) {
            this.getRouter().navTo("job", { jobId: this.rowOf(event).id });
        },

        onNewQuery() {
            this.getRouter().navTo("query");
        }
    });
});
