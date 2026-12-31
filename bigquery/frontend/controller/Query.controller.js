sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "sap/m/Column",
    "sap/m/ColumnListItem",
    "sap/m/Text",
    "../model/api"
], (BaseController, JSONModel, Column, ColumnListItem, Text, api) => {
    "use strict";

    const empty = () => ({ sql: "", useLegacySql: false, maxResults: 100, job: null });

    /** Runs a query, or shows an earlier one with its result. */
    return BaseController.extend("uim.gdc.bigquery.controller.Query", {
        onInit() {
            const model = new JSONModel(empty());
            // Results may exceed the default limit of 100 rows.
            model.setSizeLimit(10000);
            this.getView().setModel(model);
            this.onRoute("query", (routeArguments) => {
                const table = routeArguments["?query"]?.table;
                this._show({ ...empty(), sql: table ? `SELECT * FROM ${table}` : "" });
            });
            this.onRoute("job", ({ jobId }) => {
                // Already on the page after running the query.
                if (model.getProperty("/job/id") !== jobId) {
                    this._show(empty());
                    this.run(async () => this._showJob(await api.get(api.path("jobs", jobId))));
                }
            });
        },

        onRun() {
            const { sql, useLegacySql, maxResults } = this.getView().getModel().getData();
            this.run(async () => {
                const job = await api.post("jobs/query", { sql, useLegacySql, maxResults });
                this._showJob(job);
                // Running queries does not imply reading them later.
                if (this.getSession().getProperty("/can/jobRead")) {
                    this.getRouter().navTo("job", { jobId: job.id });
                }
            });
        },

        _showJob(job) {
            const { sql, useLegacySql, maxResults } = job;
            this._show({ sql, useLegacySql, maxResults, job });
        },

        _show(data) {
            const table = this.byId("result");
            table.unbindItems();
            table.destroyColumns();
            this.getView().getModel().setData(data);
            if (!data.job) {
                return;
            }
            // Plain values: column names must not be parsed as bindings.
            data.job.columns.forEach((name) => {
                const header = new Text();
                header.setText(name);
                table.addColumn(new Column({ header }));
            });
            table.bindItems({
                path: "/job/rows",
                template: new ColumnListItem({
                    cells: data.job.columns.map((_, index) => new Text({ text: { path: String(index) } }))
                })
            });
        },

        summary(job) {
            return job
                ? this.text("resultSummary", [
                    job.totalRows,
                    this.formatter.fileSize(job.totalBytesProcessed),
                    this.formatter.dateTime(job.createdAt),
                    job.createdBy
                ])
                : "";
        }
    });
});
