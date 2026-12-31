sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "sap/ui/model/Filter",
    "sap/ui/model/FilterOperator"
], (BaseController, JSONModel, Filter, FilterOperator) => {
    "use strict";

    /**
     * Base of pages with one filterable table (id "table") and search field (id "filter").
     * Subclasses define `routeName`, `filterPaths` and `loadData(routeArguments)`, which
     * resolves to the view model with the rows in `items`.
     */
    return BaseController.extend("uim.gdc.cloudstorage.controller.ListController", {
        onInit() {
            this.getView().setModel(new JSONModel({ items: [] }));
            this.getRouter().getRoute(this.routeName).attachPatternMatched((event) => {
                this._arguments = event.getParameter("arguments");
                // Set by the central search to show the hit.
                const query = this._arguments["?query"]?.q || "";
                this.byId("filter").setValue(query);
                this._filter(query);
                this.getView().getModel().setData({ items: [] });
                this.refresh();
            });
        },

        refresh() {
            const requested = this._arguments;
            return this.run(async () => {
                const data = await this.loadData(requested);
                if (requested === this._arguments) {
                    this.getView().getModel().setData(data);
                }
            });
        },

        onRefresh() {
            this.refresh();
        },

        onFilter(event) {
            this._filter(event.getParameter("newValue"));
        },

        _filter(query) {
            const filters = query
                ? [new Filter(this.filterPaths.map((path) => new Filter(path, FilterOperator.Contains, query)), false)]
                : [];
            this.byId("table").getBinding("items").filter(filters);
        },

        /** The row an event of a table item or of a control inside it belongs to. */
        rowOf(event) {
            return event.getSource().getBindingContext().getObject();
        }
    });
});
