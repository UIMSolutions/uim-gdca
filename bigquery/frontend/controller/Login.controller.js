sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "sap/base/i18n/Localization",
    "../model/api"
], (BaseController, JSONModel, Localization, api) => {
    "use strict";

    const TENANT_KEY = "uim.gdc.bigquery.tenant";

    return BaseController.extend("uim.gdc.bigquery.controller.Login", {
        onInit() {
            const preferred = Localization.getLanguage().split("-")[0];
            const languages = this.getOwnerComponent().getModel("languages").getData();
            const language = languages.some(({ code }) => code === preferred) ? preferred : "en";
            this.getView().setModel(new JSONModel({ language }));
            this.getRouter().getRoute("login").attachPatternMatched(() => {
                const model = this.getView().getModel();
                model.setData({
                    language: model.getProperty("/language"),
                    tenant: window.localStorage.getItem(TENANT_KEY) || "",
                    username: "",
                    password: "",
                    error: ""
                });
            });
        },

        onLanguageChange(event) {
            this.getOwnerComponent().setLanguage(event.getParameter("selectedItem").getKey());
        },

        async onLogin() {
            const view = this.getView();
            const model = view.getModel();
            const { tenant, username, password } = model.getData();
            model.setProperty("/error", "");
            view.setBusy(true);
            try {
                const profile = await api.post("auth/login", { tenant, username, password });
                window.localStorage.setItem(TENANT_KEY, profile.tenant.name);
                await this.getOwnerComponent().startSession(profile);
                this.getOwnerComponent().openStartPage();
            } catch (error) {
                model.setProperty("/error", this.getOwnerComponent().findText(`error.${error.code}`, error.message));
            } finally {
                model.setProperty("/password", "");
                view.setBusy(false);
            }
        }
    });
});
