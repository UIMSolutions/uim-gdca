module app;

import std.process : environment;
import std.stdio : stderr;

import vibe.core.core : runApplication;
import vibe.core.log : logInfo, logWarn;

import uim.gdc.bigquery;

/// Composition root: the only place that knows both ports and adapters.
int main() {
    try {
        return run(loadSettings());
    } catch (Exception e) {
        stderr.writeln("gdc-bigquery-service: ", e.msg);
        return 1;
    }
}

private IDocumentStore openStore(Settings settings) {
    switch (settings.storage) {
    case "mongodb":
        return new MongoDocumentStore(settings.mongodbUrl);
    case "postgres":
        return new PostgresDocumentStore(settings.postgresUrl);
    case "file":
        return new FileDocumentStore(settings.dataDir);
    default:
        return null;
    }
}

private int run(Settings settings) {
    auto store = openStore(settings);

    IRepository!T repository(T)(string kind) {
        if (store is null) {
            return new MemoryRepository!T;
        }
        return new DocumentRepository!T(store, kind);
    }

    auto clock = new SystemClock;
    auto identifiers = new UUIDIdentifierGenerator;
    auto hasher = new Pbkdf2PasswordHasher;
    auto tokens = new SecureTokenService;
    auto sessions = new MemorySessionStore;
    auto datasets = repository!Dataset("datasets");
    auto tables = repository!Table("tables");
    auto jobs = repository!QueryJob("jobs");
    auto notifications = repository!Notification("notifications");
    auto directory = new IdentityDirectory(repository!Tenant("tenants"), repository!User("users"),
        repository!Role("roles"));
    auto notifier = new Notifier(notifications, directory, clock, identifiers);
    auto tenants = new TenantManagementService(directory, hasher, notifier, clock, identifiers);

    if (store is null) {
        logWarn("STORAGE is memory: all data is lost when the service stops");
    }
    if (tenants.needsBootstrap) {
        auto username = environment.get("ADMIN_USERNAME", "admin");
        auto password = environment.get("ADMIN_PASSWORD", "");
        auto generated = password.length == 0;
        if (generated) {
            password = tokens.createToken()[0 .. 24];
        }
        tenants.bootstrap(username, password);
        logInfo("created tenant 'system' with administrator '%s'", username);
        if (generated) {
            logWarn("initial password (shown only once, must be changed at first login): %s", password);
        }
    }

    auto listener = startServer(settings, UseCases(
        new AuthenticationService(directory, sessions, hasher, tokens, notifier, clock,
            settings.sessionHours * 3600L),
        new ProfileService(directory, clock),
        new CatalogService(datasets, tables, notifier, clock, identifiers),
        new QueryService(datasets, tables, jobs, new SimulatedQueryEngine, clock, identifiers),
        new UserManagementService(directory, sessions, hasher, notifier, clock, identifiers),
        new RoleManagementService(directory, clock, identifiers),
        tenants,
        new NotificationService(notifications),
        new SearchService(datasets, tables, jobs, directory)
    ), new PropertyTexts);
    scope (exit) listener.stopListening();
    logInfo("gdc-bigquery-service listening on %s:%s, storage: %s", settings.bind, settings.port, settings.storage);
    return runApplication();
}
