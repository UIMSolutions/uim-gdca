sap.ui.define(["./ListController", "../model/api"], (ListController, api) => {
    "use strict";

    return ListController.extend("uim.gdc.cloudstorage.controller.Users", {
        routeName: "users",
        filterPaths: ["username", "displayName", "email"],

        async loadData() {
            const [users, roles] = await Promise.all([api.get("users"), api.get("roles")]);
            const names = Object.fromEntries(roles.map(({ id, name }) => [id, name]));
            return { roles, items: users.map((user) => ({ ...user, roles: user.roleIds.map((id) => names[id]) })) };
        },

        _roles() {
            return this.getView().getModel().getProperty("/roles")
                .map(({ id, name }) => ({ id, name: this.roleName(name) }));
        },

        onCreate() {
            this.openDialog("UserDialog", {
                isNew: true, username: "", displayName: "", email: "", password: "",
                roleIds: [], active: true, roles: this._roles()
            });
        },

        onEdit(event) {
            const user = this.rowOf(event);
            this.openDialog("UserDialog", {
                ...user, roleIds: [...user.roleIds], isNew: false, password: "", roles: this._roles()
            });
        },

        async onSave() {
            const { isNew, id, username, displayName, email, password, roleIds, active } = this.getDialogData();
            const save = () => isNew
                ? api.post("users", { username, displayName, email, password, roleIds })
                : api.put(api.path("users", id), { displayName, email, roleIds, active });
            if (await this.saveDialog(save, "saved")) {
                // The signed-in user may have changed their own roles or name.
                if (id === this.getSession().getProperty("/user/id")) {
                    this.getOwnerComponent().updateSession(await api.get("me"));
                }
                this.refresh();
            }
        },

        onResetPassword(event) {
            const { id, username } = this.rowOf(event);
            this.openDialog("ResetPasswordDialog", { id, username, password: "" });
        },

        onSavePassword() {
            const { id, password } = this.getDialogData();
            this.saveDialog(() => api.post(`${api.path("users", id)}/password`, { password }), "saved");
        },

        async onDelete(event) {
            const { id, username } = this.rowOf(event);
            if (await this.confirmDelete(username) && await this.run(() => api.remove(api.path("users", id)), "deleted")) {
                this.refresh();
            }
        }
    });
});
