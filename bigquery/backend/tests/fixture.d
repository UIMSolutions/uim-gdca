module fixture;

import std.conv : to;

import uim.gdc.bigquery;

enum strongPassword = "correct horse battery";

/// Asserts that the action fails with the given business error code.
void assertFails(string code, void delegate() @safe action, string file = __FILE__, size_t line = __LINE__) @safe {
    import core.exception : AssertError;

    string actual = "no error";
    try {
        action();
    } catch (BigQueryException e) {
        actual = e.code;
    }
    if (actual != code) {
        throw new AssertError("expected " ~ code ~ " but got " ~ actual, file, line);
    }
}

class FakeClock : IClock {
    long now = 1_000_000;

    string nowIso8601() @safe {
        return "T" ~ (now++).to!string;
    }

    long nowUnix() @safe {
        return now;
    }
}

class FakeHasher : IPasswordHasher {
    string hash(string password) @safe {
        return "hashed:" ~ password;
    }

    bool verify(string password, string storedHash) @safe {
        return storedHash == hash(password);
    }
}

/// The complete application with in-memory adapters and a bootstrapped system tenant. Keeps three jobs per tenant.
class Fixture {
    FakeClock clock;
    IdentityDirectory directory;
    AuthenticationService authentication;
    ProfileService profile;
    CatalogService catalog;
    QueryService queries;
    UserManagementService users;
    RoleManagementService roles;
    TenantManagementService tenants;
    NotificationService notifications;
    SearchService search;
    Principal root;

    this() @safe {
        clock = new FakeClock;
        auto hasher = new FakeHasher;
        auto identifiers = new UUIDIdentifierGenerator;
        auto sessions = new MemorySessionStore;
        auto datasets = new MemoryRepository!Dataset;
        auto tables = new MemoryRepository!Table;
        auto jobs = new MemoryRepository!QueryJob;
        auto notificationRepository = new MemoryRepository!Notification;
        directory = new IdentityDirectory(new MemoryRepository!Tenant, new MemoryRepository!User,
            new MemoryRepository!Role);
        auto notifier = new Notifier(notificationRepository, directory, clock, identifiers);
        authentication = new AuthenticationService(directory, sessions, hasher, new SecureTokenService, notifier,
            clock, 3600);
        profile = new ProfileService(directory, clock);
        catalog = new CatalogService(datasets, tables, notifier, clock, identifiers);
        queries = new QueryService(datasets, tables, jobs, new SimulatedQueryEngine, clock, identifiers, 3);
        users = new UserManagementService(directory, sessions, hasher, notifier, clock, identifiers);
        roles = new RoleManagementService(directory, clock, identifiers);
        tenants = new TenantManagementService(directory, hasher, notifier, clock, identifiers);
        notifications = new NotificationService(notificationRepository);
        search = new SearchService(datasets, tables, jobs, directory);
        tenants.bootstrap("admin", strongPassword);
        root = signIn("system", "admin");
    }

    Principal signIn(string tenant, string username, string password = strongPassword) @safe {
        return authentication.authenticate(
            authentication.login(LoginRequest(tenant, username, password), "127.0.0.1").token);
    }

    /// Creates a tenant and returns its administrator.
    Principal addTenant(string name) @safe {
        tenants.create(root, CreateTenantRequest(name, name, "admin", strongPassword));
        return signIn(name, "admin");
    }

    string roleId(Principal actor, string name) @safe {
        foreach (role; directory.roles.list(actor.tenantId)) {
            if (role.name == name) {
                return role.id;
            }
        }
        assert(false, "no role " ~ name);
    }

    Principal addUser(Principal actor, string username, string[] roleIds) @safe {
        users.create(actor, CreateUserRequest(username, username, "", strongPassword, roleIds));
        return signIn(actor.tenant.name, username);
    }
}
