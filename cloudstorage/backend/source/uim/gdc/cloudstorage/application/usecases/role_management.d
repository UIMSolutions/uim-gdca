module uim.gdc.cloudstorage.application.usecases.role_management;

import std.algorithm.iteration : filter, uniq;
import std.algorithm.searching : any, canFind;
import std.algorithm.sorting : sort;
import std.array : array;
import std.uni : sicmp;

import uim.gdc.cloudstorage.application.dtos.requests;
import uim.gdc.cloudstorage.application.services.identity_directory;
import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

class RoleManagementService {
private:
    IdentityDirectory directory;
    IClock clock;
    IIdentifierGenerator identifiers;

    void apply(Principal actor, RoleRequest request, ref Role role) @safe {
        role.name = requireText(request.name, "name", 80);
        role.description = limitText(request.description, "description");
        role.permissions = request.permissions.dup.sort.uniq.array;
        role.updatedAt = clock.nowIso8601();

        auto grantable = grantablePermissions(actor.isSystem);
        foreach (permission; role.permissions) {
            if (!grantable.canFind(permission)) {
                throw new ValidationException("unknown_permission", "unknown permission " ~ permission);
            }
        }
        directory.requireControlOver(actor, role.permissions);
        if (directory.roles.list(actor.tenantId)
            .any!(other => other.id != role.id && sicmp(other.name, role.name) == 0)) {
            throw new ConflictException("role_exists", "role already exists");
        }
    }

    Role getChangeable(Principal actor, string id) @safe {
        auto role = directory.roles.get(actor.tenantId, id);
        if (role.builtIn) {
            throw new ConflictException("built_in_role", "built-in roles cannot be changed");
        }
        directory.requireControlOver(actor, role.permissions);
        return role;
    }

public:
    this(IdentityDirectory directory, IClock clock, IIdentifierGenerator identifiers) @safe {
        this.directory = directory;
        this.clock = clock;
        this.identifiers = identifiers;
    }

    /// Also available to those who may read users, because users refer to roles.
    Role[] list(Principal actor) @safe {
        if (!actor.can(Permission.userRead)) {
            actor.require(Permission.roleRead);
        }
        auto roles = directory.roles.list(actor.tenantId);
        roles.sort!((a, b) => a.builtIn != b.builtIn ? a.builtIn : sicmp(a.name, b.name) < 0);
        return roles;
    }

    string[] listPermissions(Principal actor) @safe {
        actor.require(Permission.roleRead);
        return grantablePermissions(actor.isSystem);
    }

    Role create(Principal actor, RoleRequest request) @safe {
        actor.require(Permission.roleManage);
        Role role;
        role.id = identifiers.generate();
        role.tenantId = actor.tenantId;
        apply(actor, request, role);
        role.createdAt = role.updatedAt;
        directory.roles.save(role);
        return role;
    }

    Role update(Principal actor, string id, RoleRequest request) @safe {
        actor.require(Permission.roleManage);
        auto role = getChangeable(actor, id);
        apply(actor, request, role);
        auto others = directory.roles.list(actor.tenantId).filter!(other => other.id != id).array;
        directory.requireAdministrator(directory.users.list(actor.tenantId), others ~ role);
        directory.roles.save(role);
        return role;
    }

    void remove(Principal actor, string id) @safe {
        actor.require(Permission.roleManage);
        getChangeable(actor, id);
        if (directory.users.list(actor.tenantId).any!(user => user.roleIds.canFind(id))) {
            throw new ConflictException("role_in_use", "the role is still assigned to users");
        }
        directory.roles.remove(actor.tenantId, id);
    }
}
