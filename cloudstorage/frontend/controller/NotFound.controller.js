sap.ui.define(["./BaseController"], (BaseController) => {
    "use strict";

    return BaseController.extend("uim.gdc.cloudstorage.controller.NotFound", {
        onHome() {
            this.getRouter().navTo("home");
        }
    });
});
