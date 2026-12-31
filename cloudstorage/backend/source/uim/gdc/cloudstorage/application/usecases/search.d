module uim.gdc.cloudstorage.application.usecases.search;

import std.algorithm.searching : canFind;
import std.string : strip;
import std.uni : toLower;

import uim.gdc.cloudstorage.application.dtos.views;
import uim.gdc.cloudstorage.application.services.identity_directory;
import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

/// Central search over everything the caller may read in their tenant.
class SearchService {
private:
    enum minQueryLength = 2;
    enum maxHitsPerType = 20;

    IRepository!BucketMetadata buckets;
    IRepository!StorageObject objects;
    IdentityDirectory directory;

public:
    this(IRepository!BucketMetadata buckets, IRepository!StorageObject objects, IdentityDirectory directory) @safe {
        this.buckets = buckets;
        this.objects = objects;
        this.directory = directory;
    }

    SearchHit[] search(Principal actor, string query) @safe {
        auto needle = query.strip().toLower();
        SearchHit[] hits;
        if (needle.length < minQueryLength) {
            return hits;
        }

        size_t[string] hitsPerType;
        void offer(SearchHit hit, string[] texts...) @safe {
            if (hitsPerType.get(hit.type, 0) >= maxHitsPerType) {
                return;
            }
            foreach (text; texts) {
                if (text.toLower().canFind(needle)) {
                    hits ~= hit;
                    hitsPerType[hit.type]++;
                    return;
                }
            }
        }

        auto tenantId = actor.tenantId;
        auto tenantBuckets = buckets.list(tenantId);
        if (actor.can(Permission.bucketRead)) {
            foreach (bucket; tenantBuckets) {
                offer(SearchHit("bucket", bucket.id, bucket.name, bucket.location), bucket.name);
            }
        }
        if (actor.can(Permission.objectRead)) {
            foreach (bucket; tenantBuckets) {
                foreach (object; objects.list(StorageObject.partitionFor(tenantId, bucket.id))) {
                    offer(SearchHit("object", object.id, object.name, bucket.name, bucket.id), object.name);
                }
            }
        }
        if (actor.can(Permission.userRead)) {
            foreach (user; directory.users.list(tenantId)) {
                offer(SearchHit("user", user.id, user.displayName, user.username),
                    user.displayName, user.username, user.email);
            }
        }
        if (actor.can(Permission.roleRead)) {
            foreach (role; directory.roles.list(tenantId)) {
                offer(SearchHit("role", role.id, role.name, role.description), role.name);
            }
        }
        if (actor.isSystem && actor.can(Permission.tenantManage)) {
            foreach (tenant; directory.tenants.list(Tenant.allTenants)) {
                offer(SearchHit("tenant", tenant.id, tenant.displayName, tenant.name),
                    tenant.displayName, tenant.name);
            }
        }
        return hits;
    }
}
