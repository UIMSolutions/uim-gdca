module uim.gdc.bigquery.application.usecases.tenant_management;

import std.algorithm.sorting : sort;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.services.identity_directory;
import uim.gdc.bigquery.application.services.notifier;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// Provisions and suspends tenants. Reserved for the system tenant.
class TenantManagementService : ITenantManagement {
private:
    IdentityDirectory directory;
    IPasswordHasher hasher;
    Notifier notifier;
    IClock clock;
    IIdentifierGenerator identifiers;
    /// Names of tenants that are being created, which can take a while.
    bool[string] reservedNames;

    void requireUniqueName(string name) @safe {
        Tenant existing;
        if (name in reservedNames || directory.findTenantByName(name, existing)) {
            throw new ConflictException("tenant_exists", "tenant already exists");
        }
    }

    void require(Principal actor) @safe {
        actor.require(Permission.tenantManage);
        if (!actor.isSystem) {
            throw new ForbiddenException("forbidden", "only the system tenant manages tenants");
        }
    }

    Role saveBuiltInRole(Tenant tenant, string name, string description, string[] permissions) @safe {
        auto role = Role(identifiers.generate(), tenant.id, name, description, permissions, true,
            tenant.createdAt, tenant.createdAt);
        directory.roles.save(role);
        return role;
    }

    /// Creates the tenant with its built-in roles and first administrator.
    Tenant provision(string id, string name, string displayName, string adminUsername, string adminPassword,
        string language) @safe {
        checkPassword(adminPassword, adminUsername);
        requireUniqueName(name);
        reservedNames[name] = true;
        scope (exit) reservedNames.remove(name);
        auto passwordHash = hasher.hash(adminPassword);

        auto now = clock.nowIso8601();
        auto tenant = Tenant(id, name, displayName, true, now, now);
        auto administrator = saveBuiltInRole(tenant, "Administrator", "Full access to the tenant",
            grantablePermissions(id == systemTenantId));
        saveBuiltInRole(tenant, "Editor", "Manage datasets and tables, run queries", [
            Permission.datasetRead, Permission.datasetWrite, Permission.tableRead, Permission.tableWrite,
            Permission.jobRead, Permission.jobRun
        ]);
        saveBuiltInRole(tenant, "Viewer", "Read datasets, tables and query results", [
            Permission.datasetRead, Permission.tableRead, Permission.jobRead
        ]);

        User user;
        user.id = identifiers.generate();
        user.tenantId = id;
        user.username = adminUsername;
        user.displayName = "Administrator";
        user.passwordHash = passwordHash;
        user.roleIds = [administrator.id];
        user.mustChangePassword = true;
        user.language = language;
        user.createdAt = user.updatedAt = now;
        directory.users.save(user);

        // Saved last: a tenant that exists is always complete.
        directory.tenants.save(tenant);
        return tenant;
    }

public:
    this(IdentityDirectory directory, IPasswordHasher hasher, Notifier notifier, IClock clock,
        IIdentifierGenerator identifiers) @safe {
        this.directory = directory;
        this.hasher = hasher;
        this.notifier = notifier;
        this.clock = clock;
        this.identifiers = identifiers;
    }

    bool needsBootstrap() @safe {
        return directory.tenants.list(Tenant.allTenants).length == 0;
    }

    /// Creates the system tenant on the first start.
    void bootstrap(string adminUsername, string adminPassword) @safe {
        provision(systemTenantId, systemTenantId, "System", normalizeUsername(adminUsername), adminPassword, "en");
    }

    Tenant[] list(Principal actor) @safe {
        require(actor);
        auto tenants = directory.tenants.list(Tenant.allTenants);
        tenants.sort!((a, b) => a.name < b.name);
        return tenants;
    }

    Tenant create(Principal actor, CreateTenantRequest request) @safe {
        require(actor);
        auto tenant = provision(
            identifiers.generate(),
            normalizeTenantName(request.name),
            requireText(request.displayName, "displayName"),
            normalizeUsername(request.adminUsername),
            request.adminPassword,
            actor.user.language
        );
        notifier.notifyHolders(actor, Permission.tenantManage, NotificationType.tenantCreated, tenant.name);
        return tenant;
    }

    /// Suspending a tenant rejects its sessions with their next request.
    Tenant update(Principal actor, string id, UpdateTenantRequest request) @safe {
        require(actor);
        auto tenant = directory.tenants.get(Tenant.allTenants, id);
        if (id == systemTenantId && !request.active) {
            throw new ConflictException("system_tenant", "the system tenant cannot be suspended");
        }
        tenant.displayName = requireText(request.displayName, "displayName");
        tenant.active = request.active;
        tenant.updatedAt = clock.nowIso8601();
        directory.tenants.save(tenant);
        return tenant;
    }
}
