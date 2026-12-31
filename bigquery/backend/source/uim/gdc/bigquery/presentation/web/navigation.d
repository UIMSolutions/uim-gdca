module uim.gdc.bigquery.presentation.web.navigation;

import std.algorithm.iteration : splitter;
import std.algorithm.searching : canFind, startsWith;
import std.string : indexOf, strip, toLower;

import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

struct NavigationItem {
    /// Also the key of the text and of the icon.
    string key;
    string path;
    Permission permission;
}

immutable NavigationItem[] navigationItems = [
    NavigationItem("datasets", "/datasets", Permission.datasetRead),
    NavigationItem("query", "/query", Permission.jobRun),
    NavigationItem("jobs", "/jobs", Permission.jobRead),
    NavigationItem("users", "/users", Permission.userRead),
    NavigationItem("roles", "/roles", Permission.roleRead),
    NavigationItem("tenants", "/tenants", Permission.tenantManage)
];

struct HelpTopic {
    string key;
    /// Empty for topics that concern everybody.
    string permission;
}

immutable HelpTopic[] helpTopics = [
    HelpTopic("start"),
    HelpTopic("datasets", Permission.datasetRead),
    HelpTopic("query", Permission.jobRun),
    HelpTopic("search"),
    HelpTopic("notifications"),
    HelpTopic("account"),
    HelpTopic("users", Permission.userRead),
    HelpTopic("roles", Permission.roleRead),
    HelpTopic("tenants", Permission.tenantManage),
    HelpTopic("api")
];

/// The help topic that explains a page.
string helpTopicOf(string page) @safe pure nothrow {
    switch (page) {
    case "datasets", "query", "search", "users", "roles", "tenants":
        return page;
    case "jobs":
        return "query";
    case "profile", "settings", "password":
        return "account";
    default:
        return "start";
    }
}

string pathOf(const SearchHit hit) @safe pure nothrow {
    switch (hit.type) {
    case "dataset":
        return "/datasets/" ~ hit.id;
    case "table":
        return "/datasets/" ~ hit.datasetId;
    case "job":
        return "/jobs/" ~ hit.id;
    default:
        return "/" ~ hit.type ~ "s";
    }
}

/// Where to continue after signing in. Only paths of this service, so that a link cannot lead elsewhere.
string safeDestination(string path) @safe pure {
    auto isLocal = path.startsWith("/") && !path.startsWith("//") && !path.canFind('\\')
        && !path.canFind!(c => c < ' ');
    return isLocal && !path.startsWith("/login") ? path : "/";
}

/// The first supported language of an Accept-Language header. Browsers send them in order of preference.
string preferredLanguage(string acceptLanguage) @safe {
    foreach (entry; acceptLanguage.splitter(',')) {
        auto end = entry.indexOf(';');
        auto tag = (end < 0 ? entry : entry[0 .. end]).strip().toLower();
        if (tag == "sr-me" || tag.startsWith("sr-latn-me")) {
            // Browsers know Montenegrin only as a variant of Serbian.
            return "cnr";
        }
        auto dash = tag.indexOf('-');
        auto language = dash < 0 ? tag : tag[0 .. dash];
        if (language == "no" || language == "nn") {
            return "nb";
        }
        if (language.isSupportedLanguage) {
            return language;
        }
    }
    return defaultLanguage;
}
