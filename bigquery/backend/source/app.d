module app;

import std.path : buildPath;
import std.process : environment;

import vibe.core.core : runApplication, runTask;
import vibe.core.log : logInfo, logWarn;
import vibe.http.router : URLRouter;
import vibe.http.server : HTTPServerErrorInfo, HTTPServerRequest, HTTPServerResponse, HTTPServerSettings, listenHTTP;

import uim.gdc.bigquery;

/// Composition root: the only place that knows both ports and adapters.
void main() {
    auto settings = loadSettings();

    IRepository!T repository(T)(string name) {
        if (settings.dataDir.length == 0) {
            return new MemoryRepository!T;
        }
        return new FileRepository!T(buildPath(settings.dataDir, name));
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

    if (settings.dataDir.length == 0) {
        logWarn("DATA_DIR is empty: all data is lost when the service stops");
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

    auto router = new URLRouter;
    registerSecurityHeaders(router, settings.ui5Origin);
    new BigQueryApi(ApiServices(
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
    ), settings.cookieSecure).register(router);
    if (settings.frontendDir.length > 0) {
        registerFrontend(router, settings.frontendDir);
    }

    auto server = new HTTPServerSettings;
    server.port = settings.port;
    server.bindAddresses = [settings.bind];
    server.maxRequestSize = settings.maxRequestBytes;
    server.errorPageHandler = (HTTPServerRequest request, HTTPServerResponse response, HTTPServerErrorInfo error) @safe {
        response.writeJsonBody(["code": error.code == 404 ? "not_found" : "invalid_request",
            "statusMessage": error.message]);
    };
    listenHTTP(server, router);
    logInfo("gdc-bigquery-service listening on %s:%s", settings.bind, settings.port);
    runApplication();
}
