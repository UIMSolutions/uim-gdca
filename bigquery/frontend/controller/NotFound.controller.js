sap.ui.define(["./BaseController"], (BaseController) => {
    "use strict";

    return BaseController.extend("uim.gdc.bigquery.controller.NotFound", {
        onHome() {
            this.getRouter().navTo("home");
        }
    });
});
