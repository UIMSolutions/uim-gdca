sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.bigquery.controller.Datasets", {
        routeName: "datasets",
        filterPaths: ["name", "location"],

        async loadData() {
            return { items: await api.get("datasets") };
        },

        onOpen(event) {
            this.getRouter().navTo("dataset", { datasetId: this.rowOf(event).id });
        },

        onCreate() {
            this.openDialog("DatasetDialog", { name: "", location: "EU" });
        },

        async onSave() {
            if (await this.saveDialog(() => api.post("datasets", this.getDialogData()), "saved")) {
                this.refresh();
            }
        },

        async onDelete(event) {
            const { id, name } = this.rowOf(event);
            if (await this.confirmDelete(name)
                && await this.run(() => api.remove(api.path("datasets", id)), "deleted")) {
                this.refresh();
            }
        }
    });
});
