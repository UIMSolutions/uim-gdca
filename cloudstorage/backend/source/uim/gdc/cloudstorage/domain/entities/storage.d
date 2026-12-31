module uim.gdc.cloudstorage.domain.entities.storage;

struct BucketMetadata {
    string id;
    string tenantId;
    string name;
    string location;
    string storageClass;
    string createdAt;
    string updatedAt;

    /// Repository partition: buckets are isolated per tenant.
    string partition() const @safe pure nothrow {
        return tenantId;
    }
}

struct StorageObject {
    string id;
    string tenantId;
    string bucketId;
    string name;
    string contentType;
    string etag;
    ulong size;
    string payload;
    string createdAt;
    string updatedAt;

    /// Objects are partitioned per tenant and bucket, so listing one bucket never scans another.
    static string partitionFor(string tenantId, string bucketId) @safe pure nothrow {
        return tenantId ~ "." ~ bucketId;
    }

    string partition() const @safe pure nothrow {
        return partitionFor(tenantId, bucketId);
    }
}
