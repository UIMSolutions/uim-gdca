module app;

import std.array : array;
import std.conv : to;
import std.datetime.systime : Clock;
import std.exception : enforce;
import std.process : environment;
import std.uuid : randomUUID;
import vibe.vibe;

struct CreateKeyRequest {
    string name;
    string algorithm = "AES-256-GCM";
    uint length = 32;
}

struct RotateKeyRequest {
    string algorithm = "AES-256-GCM";
    uint length = 32;
}

struct KeyMetadata {
    string id;
    string name;
    string algorithm;
    uint length;
    uint keyVersion;
    string state;
    string createdAt;
    string updatedAt;
}

class KeyStore {
private:
    KeyMetadata[string] records;

    static string nowIso8601() {
        return Clock.currTime().toISOExtString();
    }

public:
    KeyMetadata create(CreateKeyRequest request) {
        enforce(request.name.length > 0, "name is required");

        auto record = KeyMetadata(
            randomUUID().toString(),
            request.name,
            request.algorithm,
            request.length,
            1,
            "ENABLED",
            nowIso8601(),
            nowIso8601()
        );

        records[record.id] = record;
        return record;
    }

    KeyMetadata[] list() {
        return records.byValue.array;
    }

    KeyMetadata get(string id) {
        enforce(id in records, "key not found");
        return records[id];
    }

    KeyMetadata rotate(string id, RotateKeyRequest request) {
        enforce(id in records, "key not found");

        auto key = records[id];
        key.keyVersion += 1;
        key.algorithm = request.algorithm;
        key.length = request.length;
        key.updatedAt = nowIso8601();
        records[id] = key;

        return key;
    }

    void remove(string id) {
        enforce(id in records, "key not found");
        records.remove(id);
    }
}

class KmsApi {
private:
    KeyStore store;

public:
    this(KeyStore keyStore) {
        store = keyStore;
    }

    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() {
        return Json(["status": "ok", "service": "gdc-kms-service"]);
    }

    @method(HTTPMethod.POST)
    @path("/v1/keys")
    KeyMetadata createKey(CreateKeyRequest request) {
        try {
            return store.create(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/keys")
    KeyMetadata[] listKeys() {
        return store.list();
    }

    @method(HTTPMethod.GET)
    @path("/v1/keys/:id")
    KeyMetadata getKey(string id) {
        try {
            return store.get(id);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.POST)
    @path("/v1/keys/:id/rotate")
    KeyMetadata rotateKey(string id, RotateKeyRequest request) {
        try {
            return store.rotate(id, request);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.DELETE)
    @path("/v1/keys/:id")
    Json deleteKey(string id) {
        try {
            store.remove(id);
            return Json(["status": "deleted", "id": id]);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }
}

string envOrDefault(string key, string fallback) {
    auto value = environment.get(key, fallback);
    return value.length == 0 ? fallback : value;
}

ushort envPort() {
    try {
        return to!ushort(envOrDefault("PORT", "8080"));
    } catch (Exception) {
        return 8080;
    }
}

void main() {
    auto settings = new HTTPServerSettings;
    settings.port = envPort();
    settings.bindAddresses = [envOrDefault("BIND", "0.0.0.0")];

    auto router = new URLRouter;
    router.registerRestInterface(new KmsApi(new KeyStore));

    listenHTTP(settings, router);
    logInfo("gdc-kms-service listening on %s:%s", settings.bindAddresses[0], settings.port);
    runApplication();
}