module adapter_tests;

import std.algorithm.searching : canFind, startsWith;
import std.file : exists, rmdirRecurse, tempDir;
import std.path : buildPath;
import std.uuid : randomUUID;

import fixture;
import uim.gdc.cloudstorage;

// File repositories survive a restart, keep partitions apart and delete files.
unittest {
    auto directory = buildPath(tempDir, "gdc-cloudstorage-test-" ~ randomUUID().toString());
    scope (exit) rmdirRecurse(directory);

    auto repository = new FileRepository!User(directory);
    User user;
    user.id = "u1";
    user.tenantId = "t1";
    user.username = "jörg";
    user.roleIds = ["r1", "r2"];
    repository.save(user);
    user.displayName = "Jörg \"J\"";
    repository.save(user);

    auto reopened = new FileRepository!User(directory);
    assert(reopened.get("t1", "u1") == user);
    assertFails("not_found", { reopened.get("t2", "u1"); });
    reopened.remove("t1", "u1");
    assert(!buildPath(directory, "t1", "u1.json").exists);
    assert(new FileRepository!User(directory).list("t1").length == 0);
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
