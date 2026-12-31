module uim.gdc.cloudstorage.domain.entities.identity;

/// Id of the operator tenant. Only this tenant may hold `Permission.tenantManage`.
enum systemTenantId = "system";

struct Tenant {
    string id;
    /// Short, unique identifier users enter on the login screen.
    string name;
    string displayName;
    bool active = true;
    string createdAt;
    string updatedAt;

    /// All tenants share one partition; they are the unit of isolation, not subject to it.
    enum allTenants = "platform";

    string partition() const @safe pure nothrow {
        return allTenants;
    }
}

struct Role {
    string id;
    string tenantId;
    string name;
    string description;
    string[] permissions;
    /// Built-in roles are provisioned with the tenant and cannot be changed.
    bool builtIn;
    string createdAt;
    string updatedAt;

    string partition() const @safe pure nothrow {
        return tenantId;
    }
}

struct User {
    string id;
    string tenantId;
    string username;
    string displayName;
    string email;
    string passwordHash;
    string[] roleIds;
    bool active = true;
    bool mustChangePassword;
    string language = "en";
    string theme = "sap_fiori_3";
    bool notificationsEnabled = true;
    string lastLoginAt;
    string createdAt;
    string updatedAt;

    string partition() const @safe pure nothrow {
        return tenantId;
    }
}
