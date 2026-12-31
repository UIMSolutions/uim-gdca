module adapter_tests;

import std.algorithm.iteration : map;
import std.algorithm.searching : canFind, startsWith;
import std.array : array;
import std.file : exists, rmdirRecurse, tempDir;
import std.path : buildPath;
import std.process : environment;
import std.uuid : randomUUID;

import fixture;
import uim.gdc.bigquery;
import uim.gdc.bigquery.presentation.web.page : themeChoices;

// Every configured storage keeps entities across a restart and partitions apart.
unittest {
    auto directory = buildPath(tempDir, "gdc-bigquery-test-" ~ randomUUID().toString());
    scope (exit) rmdirRecurse(directory);
    checkStorage({ return cast(IDocumentStore) new FileDocumentStore(directory); });
    assert(!buildPath(directory, "users", "t1", "u1.json").exists);
}

// Databases are only tested where there are some: set TEST_MONGODB_URL and TEST_POSTGRES_URL.
unittest {
    auto mongodb = environment.get("TEST_MONGODB_URL", "");
    if (mongodb.length > 0) {
        checkStorage({ return cast(IDocumentStore) new MongoDocumentStore(mongodb); });
    }
    auto postgres = environment.get("TEST_POSTGRES_URL", "");
    if (postgres.length > 0) {
        checkStorage({ return cast(IDocumentStore) new PostgresDocumentStore(postgres); });
    }
}

private void checkStorage(IDocumentStore delegate() open) {
    enum kind = "users";
    auto repository = new DocumentRepository!User(open(), kind);
    User user;
    user.id = "u1";
    user.tenantId = "t1";
    user.username = "jörg";
    user.roleIds = ["r1", "r2"];
    repository.save(user);
    user.displayName = "Jörg \"J\" \0 日本";
    repository.save(user);

    auto reopened = new DocumentRepository!User(open(), kind);
    assert(reopened.get("t1", "u1") == user);
    assertFails("not_found", { reopened.get("t2", "u1"); });
    reopened.remove("t1", "u1");
    assertFails("not_found", { reopened.remove("t1", "u1"); });
    assert(new DocumentRepository!User(open(), kind).list("t1").length == 0);
}

private class BrokenStore : IDocumentStore {
    bool broken;

    void load(string kind, void delegate(string content) @safe receive) @safe {
    }

    void put(string kind, string partition, string id, string content) @safe {
        if (broken) {
            throw new Exception("disk full");
        }
    }

    void remove(string kind, string partition, string id) @safe {
        put(kind, partition, id, "");
    }
}

// A change that cannot be stored is undone and reported.
unittest {
    auto store = new BrokenStore;
    auto repository = new DocumentRepository!User(store, "users");
    User user;
    user.id = "u1";
    user.tenantId = "t1";
    user.displayName = "old";
    repository.save(user);

    store.broken = true;
    auto changed = user;
    changed.displayName = "new";
    assertFails("storage_unavailable", { repository.save(changed); });
    assertFails("storage_unavailable", { repository.remove("t1", "u1"); });
    changed.id = "u2";
    assertFails("storage_unavailable", { repository.save(changed); });
    assert(repository.list("t1") == [user]);

    store.broken = false;
    repository.save(changed);
    assert(repository.list("t1").length == 2);
}

// Wrong settings stop the start with a message that names the variable.
unittest {
    static string problemWith(void delegate(ref Settings) change) {
        Settings settings;
        change(settings);
        try {
            validated(settings);
        } catch (Exception e) {
            return e.msg;
        }
        return "";
    }

    assert(problemWith((ref settings) {}) == "");
    assert(problemWith((ref settings) { settings.storage = "oracle"; }).startsWith("STORAGE"));
    assert(problemWith((ref settings) { settings.storage = "mongodb"; }).canFind("MONGODB_URL"));
    assert(problemWith((ref settings) { settings.storage = "postgres"; }).canFind("POSTGRES_URL"));
    assert(problemWith((ref settings) { settings.tlsCert = "x"; }).canFind("TLS_KEY"));
    assert(problemWith((ref settings) { settings.sessionHours = 0; }).startsWith("SESSION_HOURS"));
    assert(problemWith((ref settings) { settings.publicDir = "nope"; }).startsWith("PUBLIC_DIR"));
    Settings withoutDirectory;
    withoutDirectory.dataDir = "";
    assert(validated(withoutDirectory).storage == "memory");
}

// Texts fall back to English and to the key, and arguments are not expanded twice.
unittest {
    auto texts = new PropertyTexts;
    assert(texts.text("de", "logout") == "Abmelden" && texts.text("ja", "save") == "保存");
    assert(texts.text("xx", "save") == "Save" && texts.text("de", "no such key") == "no such key");
    assert(texts.text("en", "confirmDelete", "{0}{1}").canFind("{0}{1}"));
    foreach (language; supportedLanguages) {
        assert(language.code == "en" || texts.text(language.code, "logout") != texts.text("en", "logout"),
            language.code);
    }
}

// The language of the browser is used before somebody signs in.
unittest {
    assert(preferredLanguage("") == "en");
    assert(preferredLanguage("de-AT,de;q=0.9,en;q=0.8") == "de");
    assert(preferredLanguage("zh, JA;q=0.5") == "ja");
    assert(preferredLanguage("nn-NO") == "nb" && preferredLanguage("sr-Latn-ME") == "cnr");
}

// A link to the login page cannot lead to another site.
unittest {
    assert(safeDestination("/jobs/1?x=y") == "/jobs/1?x=y");
    foreach (path; ["", "https://example.org", "//example.org", "/\\example.org", "/\t/example.org", "/login?next=/"]) {
        assert(safeDestination(path) == "/", path);
    }
}

// Themes chosen in OpenUI5 are kept if they look the same.
unittest {
    assert(themeChoices("sap_fiori_3_dark").map!(choice => choice.id).array
        == ["sap_horizon", "sap_fiori_3_dark", "sap_horizon_hcw", "sap_horizon_hcb"]);
}

// Password hashes are salted and verifiable.
unittest {
    auto hasher = new Pbkdf2PasswordHasher(1000);
    auto hash = hasher.hash("secret");
    assert(hash.startsWith("pbkdf2-sha256$1000$") && !hash.canFind("secret"));
    assert(hash != hasher.hash("secret"));
    assert(hasher.verify("secret", hash));
    assert(!hasher.verify("Secret", hash));
    assert(!hasher.verify("secret", "garbage"));
}

// Published PBKDF2-HMAC-SHA256 test vector: password "password", salt "salt", 4096 iterations.
unittest {
    assert(new Pbkdf2PasswordHasher().verify("password",
        "pbkdf2-sha256$4096$c2FsdA==$xeR41ZKIyEGqUw22hFxMjZYok6ABzk4RpJY4c6qYE0o="));
}

// Timestamps sort chronologically as strings and are UTC.
unittest {
    auto now = new SystemClock().nowIso8601();
    assert(now.length == "2026-01-01T00:00:00.000Z".length && now[$ - 1] == 'Z');
}
