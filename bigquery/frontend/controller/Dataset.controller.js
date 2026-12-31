sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.bigquery.controller.Dataset", {
        routeName: "dataset",
        filterPaths: ["name", "schema"],

        async loadData({ datasetId }) {
            const { datasetRead, tableRead } = this.getSession().getProperty("/can");
            // Neither permission implies the other.
            const [items, datasets] = await Promise.all([
                tableRead ? api.get(`tables?datasetId=${encodeURIComponent(datasetId)}`) : [],
                datasetRead ? api.get("datasets") : []
            ]);
            return { datasetId, items, dataset: datasets.find(({ id }) => id === datasetId) || {} };
        },

        onBack() {
            this.getRouter().navTo("datasets");
        },

        onCreate() {
            this.openDialog("TableDialog", { name: "", schema: "" });
        },

        async onSave() {
            const datasetId = this.getView().getModel().getProperty("/datasetId");
            if (await this.saveDialog(() => api.post("tables", { datasetId, ...this.getDialogData() }), "saved")) {
                this.refresh();
            }
        },

        /** Opens the query page with a query for this table. */
        onQuery(event) {
            const dataset = this.getView().getModel().getProperty("/dataset/name");
            this.getRouter().navTo("query", { "?query": { table: `${dataset}.${this.rowOf(event).name}` } });
        },

        async onDelete(event) {
            const { id, name } = this.rowOf(event);
            if (await this.confirmDelete(name)
                && await this.run(() => api.remove(api.path("tables", id)), "deleted")) {
                this.refresh();
            }
        }
    });
});
