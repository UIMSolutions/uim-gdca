module uim.gdc.cloudstorage.domain.enumerations.permission;

import std.traits : EnumMembers;

enum Permission : string {
    bucketRead = "bucket.read",
    bucketWrite = "bucket.write",
    objectRead = "object.read",
    objectWrite = "object.write",
    userRead = "user.read",
    userManage = "user.manage",
    roleRead = "role.read",
    roleManage = "role.manage",
    tenantManage = "tenant.manage"
}

/// Permissions that can be granted within a tenant.
string[] grantablePermissions(bool systemTenant) @safe pure nothrow {
    string[] result;
    foreach (permission; EnumMembers!Permission) {
        if (permission != Permission.tenantManage || systemTenant) {
            result ~= permission;
        }
    }
    return result;
}
