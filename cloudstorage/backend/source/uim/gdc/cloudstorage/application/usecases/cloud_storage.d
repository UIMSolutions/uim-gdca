module uim.gdc.cloudstorage.application.usecases.cloud_storage;

import std.algorithm.iteration : map;
import std.algorithm.searching : any;
import std.algorithm.sorting : sort;
import std.array : array;
import std.string : toUpper;
import std.uni : sicmp;

import uim.gdc.cloudstorage.application.dtos.requests;
import uim.gdc.cloudstorage.application.dtos.views;
import uim.gdc.cloudstorage.application.services.notifier;
import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

class CloudStorageService {
private:
    IRepository!BucketMetadata buckets;
    IRepository!StorageObject objects;
    Notifier notifier;
    IClock clock;
    IIdentifierGenerator identifiers;

    static string textOr(string value, string fallback, string field) @safe {
        auto text = limitText(value, field);
        return text.length > 0 ? text : fallback;
    }

    /// Partition of the bucket's objects, after checking that the caller's tenant owns the bucket.
    string openBucket(Principal actor, string bucketId) @safe {
        buckets.get(actor.tenantId, bucketId);
        return StorageObject.partitionFor(actor.tenantId, bucketId);
    }

public:
    this(IRepository!BucketMetadata buckets, IRepository!StorageObject objects, Notifier notifier, IClock clock,
        IIdentifierGenerator identifiers) @safe {
        this.buckets = buckets;
        this.objects = objects;
        this.notifier = notifier;
        this.clock = clock;
        this.identifiers = identifiers;
    }

    BucketMetadata createBucket(Principal actor, CreateBucketRequest request) @safe {
        actor.require(Permission.bucketWrite);
        auto name = requireText(request.name, "name");
        if (buckets.list(actor.tenantId).any!(bucket => sicmp(bucket.name, name) == 0)) {
            throw new ConflictException("bucket_exists", "bucket already exists");
        }

        auto now = clock.nowIso8601();
        auto bucket = BucketMetadata(
            identifiers.generate(),
            actor.tenantId,
            name,
            textOr(request.location, "EU", "location").toUpper(),
            textOr(request.storageClass, "STANDARD", "storageClass").toUpper(),
            now,
            now
        );
        buckets.save(bucket);
        notifier.notifyHolders(actor, Permission.bucketRead, NotificationType.bucketCreated, name);
        return bucket;
    }

    BucketMetadata[] listBuckets(Principal actor) @safe {
        actor.require(Permission.bucketRead);
        auto result = buckets.list(actor.tenantId);
        result.sort!((a, b) => sicmp(a.name, b.name) < 0);
        return result;
    }

    StorageObject uploadObject(Principal actor, string bucketId, UploadObjectRequest request) @safe {
        actor.require(Permission.objectWrite);
        auto partition = openBucket(actor, bucketId);
        auto name = requireText(request.objectName, "objectName", 1024);
        if (objects.list(partition).any!(object => sicmp(object.name, name) == 0)) {
            throw new ConflictException("object_exists", "object already exists in bucket");
        }

        auto now = clock.nowIso8601();
        auto object = StorageObject(
            identifiers.generate(),
            actor.tenantId,
            bucketId,
            name,
            textOr(request.contentType, "application/octet-stream", "contentType"),
            identifiers.generate(),
            request.payload.length,
            request.payload,
            now,
            now
        );
        objects.save(object);
        return object;
    }

    /// Metadata only; the payload is delivered by `getObject`.
    ObjectView[] listObjects(Principal actor, string bucketId) @safe {
        actor.require(Permission.objectRead);
        auto result = objects.list(openBucket(actor, bucketId)).map!(object => ObjectView.of(object)).array;
        result.sort!((a, b) => sicmp(a.name, b.name) < 0);
        return result;
    }

    StorageObject getObject(Principal actor, string bucketId, string objectId) @safe {
        actor.require(Permission.objectRead);
        return objects.get(openBucket(actor, bucketId), objectId);
    }

    void deleteObject(Principal actor, string bucketId, string objectId) @safe {
        actor.require(Permission.objectWrite);
        auto partition = openBucket(actor, bucketId);
        auto name = objects.get(partition, objectId).name;
        objects.remove(partition, objectId);
        notifier.notifyHolders(actor, Permission.objectRead, NotificationType.objectDeleted, name);
    }
}
