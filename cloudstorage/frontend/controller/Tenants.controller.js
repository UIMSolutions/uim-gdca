sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.cloudstorage.controller.Tenants", {
        routeName: "tenants",
        filterPaths: ["name", "displayName"],

        async loadData() {
            return { items: await api.get("tenants") };
        },

        onCreate() {
            this.openDialog("TenantDialog", {
                isNew: true, name: "", displayName: "", active: true, adminUsername: "admin", adminPassword: ""
            });
        },

        onEdit(event) {
            this.openDialog("TenantDialog", { ...this.rowOf(event), isNew: false });
        },

        async onSave() {
            const { isNew, id, name, displayName, active, adminUsername, adminPassword } = this.getDialogData();
            const save = () => isNew
                ? api.post("tenants", { name, displayName, adminUsername, adminPassword })
                : api.put(api.path("tenants", id), { displayName, active });
            if (await this.saveDialog(save, "saved")) {
                this.refresh();
            }
        }
    });
});
