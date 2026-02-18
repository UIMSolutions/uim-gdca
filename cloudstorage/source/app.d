module app;

import std.array : array;
import std.conv : to;
import std.datetime.systime : Clock;
import std.exception : enforce;
import std.process : environment;
import std.string : toLower;
import std.uuid : randomUUID;
import vibe.vibe;

struct CreateBucketRequest {
    string name;
    string location = "EU";
    string storageClass = "STANDARD";
}

struct BucketMetadata {
    string id;
    string name;
    string location;
    string storageClass;
    string createdAt;
    string updatedAt;
}

struct UploadObjectRequest {
    string objectName;
    string contentType = "application/octet-stream";
    string payload;
}

struct StorageObject {
    string id;
    string bucketId;
    string name;
    string contentType;
    string etag;
    ulong size;
    string payload;
    string createdAt;
    string updatedAt;
}

class CloudStorageStore {
private:
    BucketMetadata[string] buckets;
    StorageObject[string] objects;

    static string nowIso8601() @safe {
        return Clock.currTime().toISOExtString();
    }

public:
    BucketMetadata createBucket(CreateBucketRequest request) @safe {
        enforce(request.name.length > 0, "name is required");

        foreach (bucket; buckets.byValue) {
            enforce(bucket.name.toLower() != request.name.toLower(), "bucket already exists");
        }

        auto item = BucketMetadata(
            randomUUID().toString(),
            request.name,
            request.location.length > 0 ? request.location.toUpper() : "EU",
            request.storageClass.length > 0 ? request.storageClass.toUpper() : "STANDARD",
            nowIso8601(),
            nowIso8601()
        );

        buckets[item.id] = item;
        return item;
    }

    BucketMetadata[] listBuckets() @safe {
        return buckets.byValue.array;
    }

    StorageObject uploadObject(string bucketId, UploadObjectRequest request) @safe {
        enforce(bucketId.length > 0, "bucketId is required");
        enforce(bucketId in buckets, "bucket not found");
        enforce(request.objectName.length > 0, "objectName is required");

        foreach (obj; objects.byValue) {
            if (obj.bucketId == bucketId && obj.name.toLower() == request.objectName.toLower()) {
                enforce(false, "object already exists in bucket");
            }
        }

        auto payload = request.payload;
        auto size = cast(ulong)payload.length;

        auto item = StorageObject(
            randomUUID().toString(),
            bucketId,
            request.objectName,
            request.contentType.length > 0 ? request.contentType : "application/octet-stream",
            randomUUID().toString(),
            size,
            payload,
            nowIso8601(),
            nowIso8601()
        );

        objects[item.id] = item;
        return item;
    }

    StorageObject[] listObjects(string bucketId) @safe {
        enforce(bucketId.length > 0, "bucketId is required");
        enforce(bucketId in buckets, "bucket not found");

        StorageObject[] result;
        foreach (obj; objects.byValue) {
            if (obj.bucketId == bucketId) {
                result ~= obj;
            }
        }

        return result;
    }

    StorageObject getObject(string bucketId, string objectId) @safe {
        enforce(bucketId.length > 0, "bucketId is required");
        enforce(objectId.length > 0, "object id is required");
        enforce(bucketId in buckets, "bucket not found");
        enforce(objectId in objects, "object not found");

        auto obj = objects[objectId];
        enforce(obj.bucketId == bucketId, "object not found in bucket");
        return obj;
    }

    Json deleteObject(string bucketId, string objectId) @safe {
        auto obj = getObject(bucketId, objectId);
        objects.remove(obj.id);

        Json response;
        response["status"] = "deleted";
        response["bucketId"] = bucketId;
        response["objectId"] = objectId;
        return response;
    }
}

interface ICloudStorageApi {
    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/buckets")
    BucketMetadata createBucket(CreateBucketRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/buckets")
    BucketMetadata[] listBuckets() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/buckets/:id/objects")
    StorageObject uploadObject(string _id, UploadObjectRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/buckets/:id/objects")
    StorageObject[] listObjects(string _id) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/buckets/:id/objects/:objectId")
    StorageObject getObject(string _id, string _objectId) @safe;

    @method(HTTPMethod.DELETE)
    @path("/v1/buckets/:id/objects/:objectId")
    Json deleteObject(string _id, string _objectId) @safe;
}

class CloudStorageApi : ICloudStorageApi {
private:
    CloudStorageStore store;

public:
    this(CloudStorageStore cloudStorageStore) @safe {
        store = cloudStorageStore;
    }

    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe {
        Json payload;
        payload["status"] = "ok";
        payload["service"] = "gdc-cloudstorage-service";
        return payload;
    }

    @method(HTTPMethod.POST)
    @path("/v1/buckets")
    BucketMetadata createBucket(CreateBucketRequest request) @safe {
        try {
            return store.createBucket(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/buckets")
    BucketMetadata[] listBuckets() @safe {
        return store.listBuckets();
    }

    @method(HTTPMethod.POST)
    @path("/v1/buckets/:id/objects")
    StorageObject uploadObject(string _id, UploadObjectRequest request) @safe {
        try {
            return store.uploadObject(_id, request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/buckets/:id/objects")
    StorageObject[] listObjects(string _id) @safe {
        try {
            return store.listObjects(_id);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/buckets/:id/objects/:objectId")
    StorageObject getObject(string _id, string _objectId) @safe {
        try {
            return store.getObject(_id, _objectId);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.DELETE)
    @path("/v1/buckets/:id/objects/:objectId")
    Json deleteObject(string _id, string _objectId) @safe {
        try {
            return store.deleteObject(_id, _objectId);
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
    router.registerRestInterface(new CloudStorageApi(new CloudStorageStore));

    listenHTTP(settings, router);
    logInfo("gdc-cloudstorage-service listening on %s:%s", settings.bindAddresses[0], settings.port);
    runApplication();
}
