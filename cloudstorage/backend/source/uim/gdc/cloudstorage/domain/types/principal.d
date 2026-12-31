module uim.gdc.cloudstorage.domain.types.principal;

import std.algorithm.searching : all, canFind;

import uim.gdc.cloudstorage.domain.entities.identity;
import uim.gdc.cloudstorage.domain.enumerations.permission;
import uim.gdc.cloudstorage.domain.exceptions.errors;

/// The authenticated caller. Its tenant is the only source of tenant scoping in the use cases.
struct Principal {
    User user;
    Tenant tenant;
    string[] permissions;
    /// Identifies the session the caller used (never the token itself).
    string sessionId;

    string tenantId() const @safe pure nothrow {
        return tenant.id;
    }

    bool isSystem() const @safe pure nothrow {
        return tenant.id == systemTenantId;
    }

    bool can(string permission) const @safe pure {
        return permissions.canFind(permission);
    }

    bool canAll(const string[] required) const @safe pure {
        return required.all!(permission => can(permission));
    }

    void require(Permission permission) const @safe {
        if (!can(permission)) {
            throw new ForbiddenException("forbidden", "missing permission " ~ permission);
        }
    }
}
