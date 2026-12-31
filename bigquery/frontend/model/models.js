sap.ui.define(["sap/ui/model/json/JSONModel"], (JSONModel) => {
    "use strict";

    const anonymousSession = () => ({
        authenticated: false,
        ready: false,
        mustChangePassword: false,
        initials: "",
        user: {},
        tenant: {},
        roles: [],
        settings: {},
        can: {}
    });

    /** "dataset.write" becomes "datasetWrite", so that bindings can address it. */
    const flagName = (permission) => permission.replace(/\.(\w)/, (_, letter) => letter.toUpperCase());

    const initialsOf = (name) => name.split(/\s+/).filter(Boolean).map((word) => word[0]).slice(0, 2).join("").toUpperCase();

    return {
        anonymousSession,
        flagName,
        initialsOf,

        createSessionModel: () => new JSONModel(anonymousSession()),

        createNotificationModel: () => new JSONModel({ items: [], unread: 0 }),

        /** Permissions only control what is shown; the backend enforces them. */
        applyProfile(model, profile) {
            model.setData({
                authenticated: true,
                ready: !profile.user.mustChangePassword,
                mustChangePassword: profile.user.mustChangePassword,
                initials: initialsOf(profile.user.displayName),
                user: profile.user,
                tenant: profile.tenant,
                roles: profile.roles,
                settings: profile.settings,
                can: Object.fromEntries(profile.permissions.map((permission) => [flagName(permission), true]))
            });
        }
    };
});
