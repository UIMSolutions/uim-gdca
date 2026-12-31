module uim.gdc.cloudstorage.infrastructure.configuration.settings;

import std.conv : ConvException, to;
import std.file : exists, readText;
import std.process : environment;

import vibe.data.json : deserializeJson;
import vibe.data.serialization : optional;

/// Defaults, overridden by the configuration file, overridden by environment variables.
struct Settings {
@optional:
    ushort port = 8080;
    string bind = "0.0.0.0";
    /// Directory for persistent data. Empty keeps everything in memory.
    string dataDir = "data/store";
    /// Directory of the UI5 application. Empty serves the API only.
    string frontendDir = "../frontend";
    /// Origin the browser may load OpenUI5 from; must match frontend/index.html.
    string ui5Origin = "https://sdk.openui5.org";
    /// Switch off only for plain HTTP access through a host other than localhost.
    bool cookieSecure = true;
    uint sessionHours = 8;
    size_t maxRequestBytes = 10 * 1024 * 1024;
}

Settings loadSettings() @safe {
    Settings settings;
    auto file = environment.get("CONFIG_FILE", "config/default.json");
    if (file.exists) {
        settings = deserializeJson!Settings(readText(file));
    } else if ("CONFIG_FILE" in environment) {
        throw new Exception("CONFIG_FILE " ~ file ~ " does not exist");
    }

    overrideFrom("PORT", settings.port);
    overrideFrom("BIND", settings.bind);
    overrideFrom("DATA_DIR", settings.dataDir);
    overrideFrom("FRONTEND_DIR", settings.frontendDir);
    overrideFrom("UI5_ORIGIN", settings.ui5Origin);
    overrideFrom("COOKIE_SECURE", settings.cookieSecure);
    overrideFrom("SESSION_HOURS", settings.sessionHours);
    overrideFrom("MAX_REQUEST_BYTES", settings.maxRequestBytes);
    return settings;
}

private void overrideFrom(T)(string key, ref T target) @safe {
    if (key !in environment) {
        return;
    }
    auto value = environment[key];
    try {
        target = value.to!T;
    } catch (ConvException) {
        throw new Exception("invalid value for " ~ key ~ ": " ~ value);
    }
}
