sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "../model/api"
], (BaseController, JSONModel, api) => {
    "use strict";

    return BaseController.extend("uim.gdc.cloudstorage.controller.Settings", {
        onInit() {
            this.getView().setModel(new JSONModel({}));
            this.getRouter().getRoute("settings").attachPatternMatched(() => this._reset());
            // The language can also be changed in the user menu while this page is open.
            this._settingsBinding = this.getSession().bindProperty("/settings");
            this._settingsBinding.attachChange(() => this._reset());
        },

        onExit() {
            this._settingsBinding.destroy();
        },

        _reset() {
            this.getView().getModel().setData({ ...this.getSession().getProperty("/settings") });
        },

        onSave() {
            this.run(async () => {
                const profile = await api.put("me/settings", this.getView().getModel().getData());
                this.getOwnerComponent().updateSession(profile);
                await this.getOwnerComponent().setLanguage(profile.settings.language);
            }, "saved");
        }
    });
});
