module uim.gdc.bigquery.presentation.web.page;

import std.algorithm.iteration : filter, map;
import std.algorithm.searching : canFind, endsWith;
import std.array : array, join, split;
import std.conv : to;
import std.format : format;
import std.range : take;
import std.uni : toUpper;

import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports.services.texts;
import uim.gdc.bigquery.presentation.web.navigation;

enum serviceVersion = "0.3.0";

/// What all templates need: the texts, the signed-in user and the state of the layout.
final class Page {
@safe:
    private ITexts texts;

    /// Key of the title, and of the entry in the navigation.
    string key;
    string language;
    bool signedIn;
    ProfileView profile;
    NotificationList notifications;
    bool navigationOpen;
    bool asideOpen;
    /// Name of the storage and whether there is an OpenUI5 application.
    string storage;
    bool hasUi5;
    /// Text shown after a successful change.
    string notice;

    this(ITexts texts, string key, string language) {
        this.texts = texts;
        this.key = key;
        this.language = language;
    }

    string t(string key, string[] arguments...) {
        return texts.text(language, key, arguments);
    }

    string find(string key, string fallback) {
        return texts.find(language, key, fallback);
    }

    /// False while the user has to replace a temporary password.
    bool ready() const {
        return signedIn && !profile.user.mustChangePassword;
    }

    bool can(string permission) const {
        return permission.length == 0 || profile.permissions.canFind(permission);
    }

    string displayName() const {
        return profile.user.displayName;
    }

    string initials() const {
        return profile.user.displayName.split.map!(word => word.take(1).to!string).take(2).join.toUpper();
    }

    /* ---- theme ---- */

    string theme() const {
        return isDark(profile.settings.theme) ? "dark" : "light";
    }

    string contrast() const {
        return isHighContrast(profile.settings.theme) ? "high" : "normal";
    }

    /* ---- texts of data ---- */

    string roleName(string name) {
        return find("role." ~ name, name);
    }

    string roleDescription(const Role role) {
        return role.builtIn ? find("roleDescription." ~ role.name, role.description) : role.description;
    }

    string roleNames(const UserView user, const Role[] roles) {
        return roles.filter!(role => user.roleIds.canFind(role.id)).map!(role => roleName(role.name)).array.join(", ");
    }

    string storageName() {
        return find("storage." ~ storage, storage);
    }

    const(HelpTopic)[] topics() const {
        return helpTopics.filter!(topic => can(topic.permission)).array;
    }

    const(NavigationItem)[] navigation() const {
        return navigationItems.filter!(item => can(item.permission)).array;
    }

    /// Text of the badge; empty if there is nothing to read.
    string unread() const {
        return notifications.unread > 0 ? notifications.unread.to!string : "";
    }

    static string number(ulong value) {
        return value.to!string;
    }

    static string readableTime(string iso8601) {
        return iso8601.length >= 16 ? iso8601[0 .. 10] ~ " " ~ iso8601[11 .. 16] ~ " UTC" : "–";
    }

    static string readableSize(ulong bytes) {
        static immutable units = ["B", "KB", "MB", "GB", "TB"];
        double value = bytes;
        size_t unit;
        while (value >= 1000 && unit + 1 < units.length) {
            value /= 1000;
            unit++;
        }
        return unit == 0 ? bytes.to!string ~ " B" : format!"%.1f %s"(value, units[unit]);
    }
}

bool isDark(string theme) @safe pure {
    return theme.endsWith("_dark") || theme.endsWith("_hcb");
}

bool isHighContrast(string theme) @safe pure {
    return theme.endsWith("_hcb") || theme.endsWith("_hcw");
}

struct ThemeChoice {
    string id;
    string textKey;
}

/// The web pages distinguish fewer themes than OpenUI5. The current one is kept if it looks the same.
ThemeChoice[] themeChoices(string current) @safe {
    auto result = [
        ThemeChoice("sap_horizon", "themeLight"),
        ThemeChoice("sap_horizon_dark", "themeDark"),
        ThemeChoice("sap_horizon_hcw", "themeContrastLight"),
        ThemeChoice("sap_horizon_hcb", "themeContrastDark")
    ];
    foreach (ref choice; result) {
        if (isDark(choice.id) == isDark(current) && isHighContrast(choice.id) == isHighContrast(current)) {
            choice.id = current;
        }
    }
    return result;
}
