sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "../model/api"
], (BaseController, JSONModel, api) => {
    "use strict";

    return BaseController.extend("uim.gdc.cloudstorage.controller.Search", {
        onInit() {
            this.getView().setModel(new JSONModel({ query: "", hits: [] }));
            this.getRouter().getRoute("search").attachPatternMatched((event) => {
                const { query } = event.getParameter("arguments");
                const model = this.getView().getModel();
                model.setData({ query, hits: [] });
                this.run(async () => {
                    const hits = await api.get(`search?q=${encodeURIComponent(query)}`);
                    if (model.getProperty("/query") === query) {
                        model.setProperty("/hits", hits);
                    }
                });
            });
        },

        heading(query, count) {
            return this.text("searchResults", [query, count]);
        },

        typeName(type) {
            return this.text(`type.${type}`);
        },

        onOpen(event) {
            this.openHit(event.getSource().getBindingContext().getObject());
        }
    });
});
