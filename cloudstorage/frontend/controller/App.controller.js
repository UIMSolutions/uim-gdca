sap.ui.define([
    "./BaseController",
    "sap/ui/model/json/JSONModel",
    "../model/api"
], (BaseController, JSONModel, api) => {
    "use strict";

    // Routes that belong to another navigation entry.
    const parentRoutes = { bucket: "buckets" };

    return BaseController.extend("uim.gdc.cloudstorage.controller.App", {
        onInit() {
            const view = this.getView();
            view.addStyleClass(this.getOwnerComponent().getContentDensityClass());
            view.setModel(new JSONModel([]), "suggestions");
            this.getRouter().attachRouteMatched((event) => {
                const route = event.getParameter("name");
                const navigation = this.byId("navigation");
                // Pages without a navigation entry, such as the profile, select nothing.
                // The lists keep a key of their own, which they would select again when rendering.
                [navigation.getItem(), navigation.getFixedItem()].forEach((list) => list.setSelectedKey(""));
                navigation.setSelectedItem(null);
                navigation.setSelectedKey(parentRoutes[route] || route);
            });
        },

        onToggleMenu() {
            const page = this.byId("toolPage");
            page.setSideExpanded(!page.getSideExpanded());
        },

        onNavigate(event) {
            this.getRouter().navTo(event.getParameter("item").getKey());
        },

        onHome() {
            this.getRouter().navTo("home");
        },

        /* ---- search ---- */

        async onSuggest(event) {
            const query = event.getParameter("suggestValue") || "";
            const manager = event.getSource();
            const model = this.getView().getModel("suggestions");
            this._suggestQuery = query;
            if (query.trim().length < 2) {
                model.setData([]);
                return;
            }
            try {
                const hits = await api.get(`search?q=${encodeURIComponent(query)}`);
                // Ignore answers that arrive after the user typed on.
                if (this._suggestQuery === query) {
                    model.setData(hits.slice(0, 10).map((hit) => ({ ...hit, key: `${hit.type}/${hit.id}` })));
                    manager.suggest();
                }
            } catch {
                model.setData([]);
            }
        },

        onSearch(event) {
            const item = event.getParameter("suggestionItem");
            const query = (event.getParameter("query") || "").trim();
            this._suggestQuery = null;
            if (event.getParameter("clearButtonPressed")) {
                return;
            }
            if (item) {
                const key = item.getKey();
                this.openHit(this.getView().getModel("suggestions").getData().find((hit) => hit.key === key));
            } else if (query) {
                this.getRouter().navTo("search", { query });
            }
        },

        /* ---- notifications ---- */

        async onNotifications(event) {
            const button = event.getParameter("button");
            this._notifications ??= this.loadFragment({
                name: "uim.gdc.cloudstorage.view.fragment.Notifications"
            });
            (await this._notifications).openBy(button);
            this.getOwnerComponent().loadNotifications();
        },

        notificationText(type, subject, actor) {
            return this.text(`notification.${type}`, [subject, actor]);
        },

        _changeNotifications(action) {
            return this.run(async () => {
                await action();
                await this.getOwnerComponent().loadNotifications();
            });
        },

        onNotificationPress(event) {
            const { id, read } = event.getSource().getBindingContext("notifications").getObject();
            if (!read) {
                this._changeNotifications(() => api.post(`notifications/${api.path(id)}/read`));
            }
        },

        onNotificationClose(event) {
            const { id } = event.getSource().getBindingContext("notifications").getObject();
            this._changeNotifications(() => api.remove(`notifications/${api.path(id)}`));
        },

        onMarkAllRead() {
            this._changeNotifications(() => api.post("notifications/read-all"));
        },

        /* ---- user menu ---- */

        async onUserMenu(event) {
            const avatar = event.getParameter("avatar");
            this._userMenu ??= this.loadFragment({ name: "uim.gdc.cloudstorage.view.fragment.UserMenu" });
            (await this._userMenu).openBy(avatar);
        },

        onUserMenuNavigate(event) {
            this.getRouter().navTo(event.getSource().getKey());
        },

        onLanguage(event) {
            const language = event.getSource().getKey();
            this.run(async () => {
                const settings = { ...this.getSession().getProperty("/settings"), language };
                this.getOwnerComponent().updateSession(await api.put("me/settings", settings));
                await this.getOwnerComponent().setLanguage(language);
            });
        },

        onLogout() {
            this.run(async () => {
                await api.post("auth/logout");
                this.getOwnerComponent().endSession();
            });
        }
    });
});
