sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.cloudstorage.controller.Buckets", {
        routeName: "buckets",
        filterPaths: ["name", "location", "storageClass"],

        async loadData() {
            return { items: await api.get("buckets") };
        },

        onOpen(event) {
            this.getRouter().navTo("bucket", { bucketId: this.rowOf(event).id });
        },

        onCreate() {
            this.openDialog("BucketDialog", { name: "", location: "EU", storageClass: "STANDARD" });
        },

        async onSave() {
            if (await this.saveDialog(() => api.post("buckets", this.getDialogData()), "saved")) {
                this.refresh();
            }
        }
    });
});
