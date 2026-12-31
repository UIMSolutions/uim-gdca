sap.ui.define([
    "sap/ui/core/mvc/Controller",
    "sap/ui/model/json/JSONModel",
    "sap/m/MessageBox",
    "sap/m/MessageToast",
    "../model/formatter"
], (Controller, JSONModel, MessageBox, MessageToast, formatter) => {
    "use strict";

    return Controller.extend("uim.gdc.bigquery.controller.BaseController", {
        formatter,

        getRouter() {
            return this.getOwnerComponent().getRouter();
        },

        getSession() {
            return this.getOwnerComponent().getModel("session");
        },

        /** Calls back whenever the route is shown, but not while the user is being redirected to sign in. */
        onRoute(name, callback) {
            this.getRouter().getRoute(name).attachPatternMatched((event) => {
                if (this.getSession().getProperty("/ready")) {
                    callback(event.getParameter("arguments"));
                }
            });
        },

        text(key, args) {
            return this.getOwnerComponent().getText(key, args);
        },

        /** Built-in roles are stored in English; custom role names have no translation. */
        roleName(name) {
            return this.getOwnerComponent().findText(`role.${name}`, name);
        },

        roleNames(names) {
            return (names || []).map((name) => this.roleName(name)).join(", ") || "–";
        },

        /**
         * Runs a backend call with a busy indicator and reports its outcome.
         * Resolves to true on success.
         */
        async run(action, successKey, busyControl = this.getView()) {
            busyControl.setBusy(true);
            try {
                await action();
                if (successKey) {
                    MessageToast.show(this.text(successKey));
                }
                return true;
            } catch (error) {
                // An expired session is already handled by showing the login page.
                if (error.code !== "not_authenticated") {
                    MessageBox.error(this.getOwnerComponent().findText(`error.${error.code}`, error.message));
                }
                return false;
            } finally {
                if (!busyControl.isDestroyed()) {
                    busyControl.setBusy(false);
                }
            }
        },

        /** Shows a result of the central search. */
        openHit(hit) {
            const router = this.getRouter();
            switch (hit.type) {
                case "dataset":
                    router.navTo("dataset", { datasetId: hit.id });
                    break;
                case "table":
                    router.navTo("dataset", { datasetId: hit.datasetId, "?query": { q: hit.title } });
                    break;
                case "job":
                    router.navTo("job", { jobId: hit.id });
                    break;
                default:
                    router.navTo(`${hit.type}s`, { "?query": { q: hit.title } });
            }
        },

        confirmDelete(name) {
            return new Promise((resolve) => {
                MessageBox.confirm(this.text("confirmDelete", [name]), {
                    actions: [MessageBox.Action.DELETE, MessageBox.Action.CANCEL],
                    emphasizedAction: MessageBox.Action.DELETE,
                    onClose: (action) => resolve(action === MessageBox.Action.DELETE)
                });
            });
        },

        /** Opens a dialog fragment whose model "dialog" holds the given data. */
        async openDialog(fragment, data) {
            if (this._dialog) {
                return;
            }
            this._dialog = await this.loadFragment({ name: `uim.gdc.bigquery.view.fragment.${fragment}` });
            this._dialog.setModel(new JSONModel(data), "dialog");
            this._dialog.addStyleClass(this.getOwnerComponent().getContentDensityClass());
            this._dialog.attachAfterClose(() => {
                this._dialog.destroy();
                this._dialog = null;
            });
            this._dialog.open();
        },

        getDialogData() {
            return this._dialog.getModel("dialog").getData();
        },

        /** Closes the dialog only if saving worked, so that no input is lost. */
        async saveDialog(action, successKey) {
            const dialog = this._dialog;
            if (await this.run(action, successKey, dialog)) {
                // The user may have closed it with Escape while saving.
                if (!dialog.isDestroyed()) {
                    dialog.close();
                }
                return true;
            }
            return false;
        },

        onCloseDialog() {
            this._dialog.close();
        }
    });
});
