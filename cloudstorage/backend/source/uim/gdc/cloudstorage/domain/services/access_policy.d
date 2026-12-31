module uim.gdc.cloudstorage.domain.services.access_policy;

import std.algorithm.iteration : uniq;
import std.algorithm.searching : canFind;
import std.algorithm.sorting : sort;
import std.array : array;

import uim.gdc.cloudstorage.domain.entities.identity;
import uim.gdc.cloudstorage.domain.enumerations.permission;

/// Union of the permissions of all roles assigned to the user.
string[] effectivePermissions(const User user, const Role[] roles) @safe {
    string[] result;
    foreach (role; roles) {
        if (user.roleIds.canFind(role.id)) {
            result ~= role.permissions;
        }
    }
    return result.sort.uniq.array;
}

/// A tenant must always keep somebody who can manage both users and roles.
bool hasAdministrator(const User[] users, const Role[] roles) @safe {
    foreach (user; users) {
        if (user.active) {
            auto permissions = effectivePermissions(user, roles);
            if (permissions.canFind(Permission.userManage) && permissions.canFind(Permission.roleManage)) {
                return true;
            }
        }
    }
    return false;
}
