module uim.gdc.bigquery.infrastructure.configuration.settings;

import std.conv : ConvException, to;
import std.exception : enforce;
import std.file : exists, readText;
import std.process : environment;

import vibe.data.json : deserializeJson;
import vibe.data.serialization : ignore, optional;

/// Defaults, overridden by the configuration file, overridden by environment variables.
struct Settings {
@optional:
    ushort port = 8080;
    string bind = "127.0.0.1";
    /// Certificate chain and private key (PEM). With both, the service speaks HTTPS.
    string tlsCert;
    string tlsKey;
    /// memory, file, mongodb or postgres
    string storage = "file";
    /// Directory for the storage "file". Empty selects the storage "memory".
    string dataDir = "data/store";
    /// MongoDB URL; only from the environment, because it may contain a password.
    @ignore string mongodbUrl;
    /// PostgreSQL URL or connection string; only from the environment.
    @ignore string postgresUrl;
    /// Static files of the web pages.
    string publicDir = "public";
    /// Directory of the UI5 application, served under /ui5/. Empty switches it off.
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
    overrideFrom("TLS_CERT", settings.tlsCert);
    overrideFrom("TLS_KEY", settings.tlsKey);
    overrideFrom("STORAGE", settings.storage);
    overrideFrom("DATA_DIR", settings.dataDir);
    overrideFrom("MONGODB_URL", settings.mongodbUrl);
    overrideFrom("POSTGRES_URL", settings.postgresUrl);
    overrideFrom("PUBLIC_DIR", settings.publicDir);
    overrideFrom("FRONTEND_DIR", settings.frontendDir);
    overrideFrom("UI5_ORIGIN", settings.ui5Origin);
    overrideFrom("COOKIE_SECURE", settings.cookieSecure);
    overrideFrom("SESSION_HOURS", settings.sessionHours);
    overrideFrom("MAX_REQUEST_BYTES", settings.maxRequestBytes);
    return validated(settings);
}

/// Completes and checks the settings. Messages name the variable to change.
Settings validated(Settings settings) @safe {
    if (settings.storage == "file" && settings.dataDir.length == 0) {
        settings.storage = "memory";
    }
    switch (settings.storage) {
    case "memory", "file":
        break;
    case "mongodb":
        enforce(settings.mongodbUrl.length > 0, "STORAGE=mongodb needs MONGODB_URL");
        break;
    case "postgres":
        enforce(settings.postgresUrl.length > 0, "STORAGE=postgres needs POSTGRES_URL");
        break;
    default:
        throw new Exception("STORAGE must be memory, file, mongodb or postgres, not " ~ settings.storage);
    }
    enforce((settings.tlsCert.length > 0) == (settings.tlsKey.length > 0), "set TLS_CERT and TLS_KEY together");
    enforce(settings.sessionHours > 0, "SESSION_HOURS must be at least 1");
    enforce(settings.publicDir.exists, "PUBLIC_DIR " ~ settings.publicDir ~ " does not exist");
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
