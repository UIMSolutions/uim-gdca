sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "sap/m/MessageBox",
    "../model/api"
], (BaseController, JSONModel, MessageBox, api) => {
    "use strict";

    const empty = () => ({ current: "", next: "", repeated: "" });

    return BaseController.extend("uim.gdc.bigquery.controller.Password", {
        onInit() {
            this.getView().setModel(new JSONModel(empty()));
            this.getRouter().getRoute("password").attachPatternMatched(() => {
                this.getView().getModel().setData(empty());
            });
        },

        async onSave() {
            const { current, next, repeated } = this.getView().getModel().getData();
            if (next !== repeated) {
                MessageBox.error(this.text("error.passwords_differ"));
                return;
            }
            const component = this.getOwnerComponent();
            const saved = await this.run(async () => {
                await api.post("me/password", { currentPassword: current, newPassword: next });
                component.updateSession(await api.get("me"));
            }, "passwordChanged");
            if (saved) {
                component.loadNotifications();
                component.openStartPage();
            }
        }
    });
});
