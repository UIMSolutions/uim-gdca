sap.ui.define([
    "sap/ui/core/UIComponent",
    "sap/ui/core/Theming",
    "sap/base/i18n/Localization",
    "sap/base/i18n/ResourceBundle",
    "sap/ui/Device",
    "sap/ui/model/json/JSONModel",
    "./model/api",
    "./model/models"
], (UIComponent, Theming, Localization, ResourceBundle, Device, JSONModel, api, models) => {
    "use strict";

    const POLL_INTERVAL = 30000;
    const LANGUAGE_KEY = "uim.gdc.bigquery.language";

    return UIComponent.extend("uim.gdc.bigquery.Component", {
        metadata: {
            manifest: "json",
            interfaces: ["sap.ui.core.IAsyncContentCreation"]
        },

        async init() {
            UIComponent.prototype.init.apply(this, arguments);
            this.setModel(models.createSessionModel(), "session");
            this.setModel(models.createNotificationModel(), "notifications");
            // Bound by formatters that use texts, because they run before a new language is loaded.
            this.setModel(new JSONModel({ revision: 0 }), "texts");
            this._pendingHash = null;

            const languages = await api.get("languages").catch(() => [{ code: "en", name: "English" }]);
            this.setModel(new JSONModel(languages), "languages");

            const language = window.localStorage.getItem(LANGUAGE_KEY);
            if (language) {
                Localization.setLanguage(language);
            }
            await this.loadBundle();

            api.onSessionLost(() => this.endSession());
            this.getRouter().attachBeforeRouteMatched(this._guardRoute, this);
            try {
                await this.startSession(await api.get("me"));
            } catch {
                // Not signed in: the route guard shows the login page.
            }
            this.getRouter().initialize();
        },

        exit() {
            clearInterval(this._pollTimer);
        },

        getContentDensityClass() {
            return Device.support.touch ? "sapUiSizeCozy" : "sapUiSizeCompact";
        },

        /* ---- texts ---- */

        async loadBundle() {
            // Not taken from the model "i18n", which may still hold the previous language at this point.
            this._bundle = await ResourceBundle.create({
                url: sap.ui.require.toUrl("uim/gdc/bigquery/i18n/i18n.properties"),
                locale: Localization.getLanguage(),
                supportedLocales: this.getManifestEntry("/sap.app/i18n/supportedLocales"),
                fallbackLocale: "",
                async: true
            });
            document.title = this._bundle.getText("appTitle");
            const texts = this.getModel("texts");
            texts.setProperty("/revision", texts.getProperty("/revision") + 1);
        },

        getText(key, args) {
            return this._bundle.getText(key, args);
        },

        /** Text for a key that may not exist. */
        findText(key, fallback) {
            return this._bundle.hasText(key) ? this._bundle.getText(key) : fallback;
        },

        async setLanguage(language) {
            window.localStorage.setItem(LANGUAGE_KEY, language);
            document.documentElement.lang = language;
            if (Localization.getLanguage() !== language) {
                Localization.setLanguage(language);
                await this.loadBundle();
            }
        },

        /* ---- session ---- */

        async startSession(profile) {
            this.updateSession(profile);
            clearInterval(this._pollTimer);
            this._pollTimer = setInterval(() => this.loadNotifications(), POLL_INTERVAL);
            await this.setLanguage(profile.settings.language);
            this.loadNotifications();
        },

        /** Takes over a profile as returned by the backend. */
        updateSession(profile) {
            models.applyProfile(this.getModel("session"), profile);
            Theming.setTheme(profile.settings.theme);
        },

        /** Forgets the user and shows the login page. */
        endSession() {
            if (!this.getModel("session").getProperty("/authenticated")) {
                return;
            }
            clearInterval(this._pollTimer);
            this.getModel("session").setData(models.anonymousSession());
            this.getModel("notifications").setData({ items: [], unread: 0 });
            this.getRouter().navTo("login", {}, true);
        },

        /** Continues where the user wanted to go before signing in. */
        openStartPage() {
            const hash = this._pendingHash;
            this._pendingHash = null;
            if (hash) {
                this.getRouter().getHashChanger().replaceHash(hash);
            } else {
                this.getRouter().navTo("home", {}, true);
            }
        },

        _rememberPage(route) {
            if (!["login", "password"].includes(route)) {
                this._pendingHash = this.getRouter().getHashChanger().getHash();
            }
        },

        _guardRoute(event) {
            const route = event.getParameter("name");
            const session = this.getModel("session").getData();
            let redirect = null;
            if (!session.authenticated) {
                if (route !== "login") {
                    this._rememberPage(route);
                    redirect = "login";
                }
            } else if (session.mustChangePassword) {
                if (route !== "password") {
                    this._rememberPage(route);
                    redirect = "password";
                }
            } else if (route === "login") {
                redirect = "home";
            }
            if (redirect) {
                // Let the current navigation finish first.
                setTimeout(() => this.getRouter().navTo(redirect, {}, true), 0);
            }
        },

        async loadNotifications() {
            const session = this.getModel("session").getData();
            if (!session.authenticated || session.mustChangePassword || document.hidden) {
                return;
            }
            try {
                const result = await api.get("notifications");
                if (this.getModel("session").getProperty("/authenticated")) {
                    this.getModel("notifications").setData(result);
                }
            } catch {
                // The next poll tries again.
            }
        }
    });
});
