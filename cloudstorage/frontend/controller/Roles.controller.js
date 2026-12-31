sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.cloudstorage.controller.Roles", {
        routeName: "roles",
        filterPaths: ["name", "description"],

        async loadData() {
            const [items, permissions] = await Promise.all([api.get("roles"), api.get("permissions")]);
            return { items, permissions };
        },

        permissionName(permission) {
            return this.text(`permission.${permission}`);
        },

        permissionNames(permissions) {
            return (permissions || []).map((permission) => this.permissionName(permission)).join(", ") || "–";
        },

        roleDescription(name, description, builtIn) {
            return builtIn ? this.getOwnerComponent().findText(`roleDescription.${name}`, description) : description;
        },

        _openDialog(role) {
            this.openDialog("RoleDialog", {
                ...role,
                choices: this.getView().getModel().getProperty("/permissions").map((id) => ({
                    id, selected: role.permissions.includes(id)
                }))
            });
        },

        onCreate() {
            this._openDialog({ name: "", description: "", permissions: [] });
        },

        onEdit(event) {
            this._openDialog(this.rowOf(event));
        },

        async onSave() {
            const { id, name, description, choices } = this.getDialogData();
            const role = {
                name, description, permissions: choices.filter(({ selected }) => selected).map((choice) => choice.id)
            };
            const save = () => id ? api.put(api.path("roles", id), role) : api.post("roles", role);
            if (await this.saveDialog(save, "saved")) {
                this.refresh();
            }
        },

        async onDelete(event) {
            const { id, name } = this.rowOf(event);
            if (await this.confirmDelete(name) && await this.run(() => api.remove(api.path("roles", id)), "deleted")) {
                this.refresh();
            }
        }
    });
});
