module uim.gdc.cloudstorage.application.services.identity_directory;

import std.algorithm.iteration : filter, map;
import std.algorithm.searching : canFind;
import std.array : array;

import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

/// Tenants, users and roles with the lookups and invariants the use cases share.
class IdentityDirectory {
    IRepository!Tenant tenants;
    IRepository!User users;
    IRepository!Role roles;

    this(IRepository!Tenant tenants, IRepository!User users, IRepository!Role roles) @safe {
        this.tenants = tenants;
        this.users = users;
        this.roles = roles;
    }

    bool findTenantByName(string name, out Tenant result) @safe {
        foreach (tenant; tenants.list(Tenant.allTenants)) {
            if (tenant.name == name) {
                result = tenant;
                return true;
            }
        }
        return false;
    }

    bool findUserByName(string tenantId, string username, out User result) @safe {
        foreach (user; users.list(tenantId)) {
            if (user.username == username) {
                result = user;
                return true;
            }
        }
        return false;
    }

    string[] permissionsOf(User user) @safe {
        return effectivePermissions(user, roles.list(user.tenantId));
    }

    string[] roleNamesOf(User user) @safe {
        return roles.list(user.tenantId).filter!(role => user.roleIds.canFind(role.id)).map!(role => role.name).array;
    }

    /// Nobody may act on an account, or a role, that is more powerful than their own.
    void requireControlOver(Principal actor, string[] permissions) @safe {
        if (!actor.canAll(permissions)) {
            throw new ForbiddenException("insufficient_privileges",
                "this requires permissions you do not have yourself");
        }
    }

    /// Checks the state the tenant would have after a change.
    static void requireAdministrator(User[] users, Role[] roles) @safe {
        if (!hasAdministrator(users, roles)) {
            throw new ConflictException("last_administrator", "the tenant needs at least one active administrator");
        }
    }
}
