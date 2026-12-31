sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "../model/api"
], (BaseController, JSONModel, api) => {
    "use strict";

    return BaseController.extend("uim.gdc.cloudstorage.controller.Profile", {
        onInit() {
            this.getView().setModel(new JSONModel({}));
            this.getRouter().getRoute("profile").attachPatternMatched(() => {
                const { displayName, email } = this.getSession().getProperty("/user");
                this.getView().getModel().setData({ displayName, email });
            });
        },

        onSave() {
            this.run(async () => {
                this.getOwnerComponent().updateSession(await api.put("me/profile", this.getView().getModel().getData()));
            }, "saved");
        },

        onChangePassword() {
            this.getRouter().navTo("password");
        }
    });
});
