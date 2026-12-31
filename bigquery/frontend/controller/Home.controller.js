sap.ui.define(["./BaseController"], (BaseController) => {
    "use strict";

    return BaseController.extend("uim.gdc.bigquery.controller.Home", {
        welcome(name) {
            return name ? this.text("welcome", [name]) : "";
        },

        onTile(event) {
            this.getRouter().navTo(event.getSource().data("route"));
        }
    });
});
