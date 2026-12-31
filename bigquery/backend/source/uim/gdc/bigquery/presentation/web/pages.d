module uim.gdc.bigquery.presentation.web.pages;

import core.time : days;
import std.algorithm.searching : canFind, find, startsWith;
import std.array : empty, front;
import std.conv : ConvException, to;
import std.range : take;
import std.string : lineSplitter;
import std.uri : encodeComponent;

import vibe.core.log : logError;
import vibe.http.common : Cookie, HTTPMethod, HTTPStatusException;
import vibe.http.router : URLRouter;
import vibe.http.server : HTTPServerRequest, HTTPServerResponse, render;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.infrastructure.configuration.settings;
import uim.gdc.bigquery.ports.services.texts;
import uim.gdc.bigquery.presentation.http.errors;
import uim.gdc.bigquery.presentation.http.session;
import uim.gdc.bigquery.presentation.http.use_cases;
import uim.gdc.bigquery.presentation.web.navigation;
import uim.gdc.bigquery.presentation.web.page;

/**
 * The user interface: Tabler pages, changed in place by htmx.
 *
 * GET renders complete pages. Changes return the new content of the page, or on failure only
 * a message, so that the user keeps the input.
 */
final class WebPages {
private:
    enum languageCookie = "gdc_bigquery_language";
    enum tenantCookie = "gdc_bigquery_tenant";
    /// Written by app.js.
    enum navigationCookie = "gdc_bigquery_nav";
    enum asideCookie = "gdc_bigquery_aside";

    alias Request = HTTPServerRequest;
    alias Response = HTTPServerResponse;
    alias Handler = void delegate(Page page, Principal actor, Request request, Response response) @safe;

    enum Access { everybody, signedIn, duringPasswordChange }

    UseCases useCases;
    ITexts texts;
    Settings settings;

public:
    this(UseCases useCases, ITexts texts, Settings settings) @safe {
        this.useCases = useCases;
        this.texts = texts;
        this.settings = settings;
    }

    void register(URLRouter router) @safe {
        with (HTTPMethod) with (Access) {
            route(router, GET, "/login", "login", &showLogin, everybody);
            route(router, POST, "/login", "login", &login, everybody);
            route(router, POST, "/logout", "login", &logout, duringPasswordChange);

            route(router, GET, "/", "home", &showHome);
            route(router, GET, "/help", "help", &showHelp);
            route(router, GET, "/search", "search", &showSearch);
            route(router, GET, "/search/suggestions", "search", &showSuggestions);

            route(router, GET, "/datasets", "datasets", &showDatasets);
            route(router, POST, "/datasets", "datasets", &createDataset);
            route(router, GET, "/datasets/:id", "datasets", &showDataset);
            route(router, DELETE, "/datasets/:id", "datasets", &deleteDataset);
            route(router, POST, "/datasets/:id/tables", "datasets", &createTable);
            route(router, DELETE, "/datasets/:id/tables/:table", "datasets", &deleteTable);

            route(router, GET, "/query", "query", &showQuery);
            route(router, POST, "/query", "query", &runQuery);
            route(router, GET, "/jobs", "jobs", &showJobs);
            route(router, GET, "/jobs/:id", "jobs", &showJob);

            route(router, GET, "/users", "users", &showUsers);
            route(router, GET, "/users/new", "users", &editUser);
            route(router, GET, "/users/:id/edit", "users", &editUser);
            route(router, GET, "/users/:id/password", "users", &editUserPassword);
            route(router, POST, "/users", "users", &createUser);
            route(router, POST, "/users/:id", "users", &updateUser);
            route(router, POST, "/users/:id/password", "users", &resetPassword);
            route(router, DELETE, "/users/:id", "users", &deleteUser);

            route(router, GET, "/roles", "roles", &showRoles);
            route(router, GET, "/roles/new", "roles", &editRole);
            route(router, GET, "/roles/:id/edit", "roles", &editRole);
            route(router, POST, "/roles", "roles", &createRole);
            route(router, POST, "/roles/:id", "roles", &updateRole);
            route(router, DELETE, "/roles/:id", "roles", &deleteRole);

            route(router, GET, "/tenants", "tenants", &showTenants);
            route(router, GET, "/tenants/new", "tenants", &editTenant);
            route(router, GET, "/tenants/:id/edit", "tenants", &editTenant);
            route(router, POST, "/tenants", "tenants", &createTenant);
            route(router, POST, "/tenants/:id", "tenants", &updateTenant);

            route(router, GET, "/profile", "profile", &showProfile);
            route(router, POST, "/profile", "profile", &updateProfile);
            route(router, GET, "/settings", "settings", &showSettings);
            route(router, POST, "/settings", "settings", &updateSettings);
            route(router, GET, "/password", "password", &showPassword, duringPasswordChange);
            route(router, POST, "/password", "password", &changePassword, duringPasswordChange);

            route(router, GET, "/notifications", "notifications", &showNotifications);
            route(router, POST, "/notifications/read-all", "notifications", &markAllRead);
            route(router, POST, "/notifications/:id/read", "notifications", &markRead);
            route(router, DELETE, "/notifications/:id", "notifications", &deleteNotification);
        }
    }

private:
    /* ---- sign-in ---- */

    void showLogin(Page page, Principal actor, Request request, Response response) @safe {
        auto destination = safeDestination(request.query.get("next", "/"));
        if (page.signedIn) {
            response.redirect(destination);
            return;
        }
        auto chosen = request.query.get("lang", "");
        if (chosen.isSupportedLanguage) {
            page.language = chosen;
            remember(response, languageCookie, chosen);
        }
        auto tenant = request.cookies.get(tenantCookie, "");
        renderPage!("login.dt", page, destination, tenant)(response);
    }

    void login(Page page, Principal actor, Request request, Response response) @safe {
        auto result = useCases.authentication.login(LoginRequest(field(request, "tenant"), field(request, "username"),
            field(request, "password")), request.clientAddress.toAddressString());
        setSessionCookie(response, result.token, settings.cookieSecure);
        remember(response, tenantCookie, result.profile.tenant.name);
        remember(response, languageCookie, result.profile.settings.language);
        leaveTo(response, safeDestination(field(request, "next")));
    }

    void logout(Page page, Principal actor, Request request, Response response) @safe {
        useCases.authentication.logout(actor);
        setSessionCookie(response, null, settings.cookieSecure);
        leaveTo(response, "/login");
    }

    /* ---- home, help and search ---- */

    void showHome(Page page, Principal actor, Request request, Response response) @safe {
        renderPage!("home.dt", page)(response);
    }

    void showHelp(Page page, Principal actor, Request request, Response response) @safe {
        renderPage!("help.dt", page)(response);
    }

    void showSearch(Page page, Principal actor, Request request, Response response) @safe {
        auto query = request.query.get("q", "");
        auto hits = useCases.search.search(actor, query);
        renderPage!("search.dt", page, query, hits)(response);
    }

    void showSuggestions(Page page, Principal actor, Request request, Response response) @safe {
        auto hits = useCases.search.search(actor, request.query.get("q", "")).take(10);
        renderPage!("suggestions.dt", page, hits)(response);
    }

    /* ---- datasets and tables ---- */

    void showDatasets(Page page, Principal actor, Request request, Response response) @safe {
        auto datasets = useCases.catalog.listDatasets(actor);
        renderPage!("datasets.dt", page, datasets)(response);
    }

    void renderDatasets(Page page, Principal actor, Response response, string notice) @safe {
        page.notice = page.t(notice);
        auto datasets = useCases.catalog.listDatasets(actor);
        renderPage!("datasets_content.dt", page, datasets)(response);
    }

    void createDataset(Page page, Principal actor, Request request, Response response) @safe {
        useCases.catalog.createDataset(actor, CreateDatasetRequest(field(request, "name"), field(request, "location")));
        renderDatasets(page, actor, response, "saved");
    }

    void deleteDataset(Page page, Principal actor, Request request, Response response) @safe {
        useCases.catalog.deleteDataset(actor, request.params["id"]);
        renderDatasets(page, actor, response, "deleted");
    }

    Dataset datasetOf(Principal actor, Request request) @safe {
        auto id = request.params["id"];
        return pick(useCases.catalog.listDatasets(actor), id);
    }

    /// Reading datasets does not imply reading their tables.
    Table[] tablesOf(Principal actor, Dataset dataset) @safe {
        return actor.can(Permission.tableRead) ? useCases.catalog.listTables(actor, dataset.id) : null;
    }

    void showDataset(Page page, Principal actor, Request request, Response response) @safe {
        auto dataset = datasetOf(actor, request);
        auto tables = tablesOf(actor, dataset);
        renderPage!("dataset.dt", page, dataset, tables)(response);
    }

    void renderDataset(Page page, Principal actor, Request request, Response response, string notice) @safe {
        page.notice = page.t(notice);
        auto dataset = datasetOf(actor, request);
        auto tables = tablesOf(actor, dataset);
        renderPage!("dataset_content.dt", page, dataset, tables)(response);
    }

    void createTable(Page page, Principal actor, Request request, Response response) @safe {
        useCases.catalog.createTable(actor, CreateTableRequest(request.params["id"], field(request, "name"),
            field(request, "schema")));
        renderDataset(page, actor, request, response, "saved");
    }

    void deleteTable(Page page, Principal actor, Request request, Response response) @safe {
        useCases.catalog.deleteTable(actor, request.params["table"]);
        renderDataset(page, actor, request, response, "deleted");
    }

    /* ---- queries ---- */

    void showQuery(Page page, Principal actor, Request request, Response response) @safe {
        QueryJob job;
        job.maxResults = 100;
        auto table = request.query.get("table", "");
        if (table.length > 0) {
            job.sql = "SELECT * FROM " ~ table;
        }
        renderPage!("query.dt", page, job)(response);
    }

    void runQuery(Page page, Principal actor, Request request, Response response) @safe {
        auto job = useCases.queries.run(actor, QueryRequest(field(request, "sql"), isChecked(request, "useLegacySql"),
            number(request, "maxResults")));
        // Running queries does not imply reading them later.
        if (actor.can(Permission.jobRead)) {
            response.headers["HX-Push-Url"] = "/jobs/" ~ job.id;
        }
        renderPage!("query_content.dt", page, job)(response);
    }

    void showJobs(Page page, Principal actor, Request request, Response response) @safe {
        auto jobs = useCases.queries.list(actor);
        renderPage!("jobs.dt", page, jobs)(response);
    }

    void showJob(Page page, Principal actor, Request request, Response response) @safe {
        auto job = useCases.queries.get(actor, request.params["id"]);
        renderPage!("query.dt", page, job)(response);
    }

    /* ---- users ---- */

    void showUsers(Page page, Principal actor, Request request, Response response) @safe {
        auto users = useCases.users.list(actor);
        auto roles = useCases.roles.list(actor);
        renderPage!("users.dt", page, users, roles)(response);
    }

    void renderUsers(Page page, Principal actor, Response response, string notice) @safe {
        page.notice = page.t(notice);
        auto users = useCases.users.list(actor);
        auto roles = useCases.roles.list(actor);
        renderPage!("users_content.dt", page, users, roles)(response);
    }

    /// For new users as well, which have no id yet.
    void editUser(Page page, Principal actor, Request request, Response response) @safe {
        UserView user;
        user.active = true;
        auto id = request.params.get("id", "");
        if (id.length > 0) {
            user = pick(useCases.users.list(actor), id);
        }
        auto roles = useCases.roles.list(actor);
        renderPage!("user_form.dt", page, user, roles)(response);
    }

    void editUserPassword(Page page, Principal actor, Request request, Response response) @safe {
        auto user = pick(useCases.users.list(actor), request.params["id"]);
        renderPage!("user_password_form.dt", page, user)(response);
    }

    void createUser(Page page, Principal actor, Request request, Response response) @safe {
        useCases.users.create(actor, CreateUserRequest(field(request, "username"), field(request, "displayName"),
            field(request, "email"), field(request, "password"), fields(request, "roleIds")));
        renderUsers(page, actor, response, "saved");
    }

    void updateUser(Page page, Principal actor, Request request, Response response) @safe {
        useCases.users.update(actor, request.params["id"], UpdateUserRequest(field(request, "displayName"),
            field(request, "email"), fields(request, "roleIds"), isChecked(request, "active")));
        if (request.params["id"] == actor.user.id) {
            // Name and permissions also appear outside of the content.
            response.headers["HX-Refresh"] = "true";
            response.writeBody("", "text/html; charset=UTF-8");
        } else {
            renderUsers(page, actor, response, "saved");
        }
    }

    void resetPassword(Page page, Principal actor, Request request, Response response) @safe {
        useCases.users.resetPassword(actor, request.params["id"], ResetPasswordRequest(field(request, "password")));
        renderUsers(page, actor, response, "saved");
    }

    void deleteUser(Page page, Principal actor, Request request, Response response) @safe {
        useCases.users.remove(actor, request.params["id"]);
        renderUsers(page, actor, response, "deleted");
    }

    /* ---- roles ---- */

    void showRoles(Page page, Principal actor, Request request, Response response) @safe {
        auto roles = useCases.roles.list(actor);
        auto permissions = useCases.roles.listPermissions(actor);
        renderPage!("roles.dt", page, roles, permissions)(response);
    }

    void renderRoles(Page page, Principal actor, Response response, string notice) @safe {
        page.notice = page.t(notice);
        auto roles = useCases.roles.list(actor);
        auto permissions = useCases.roles.listPermissions(actor);
        renderPage!("roles_content.dt", page, roles, permissions)(response);
    }

    /// For new roles as well, which have no id yet.
    void editRole(Page page, Principal actor, Request request, Response response) @safe {
        Role role;
        auto id = request.params.get("id", "");
        if (id.length > 0) {
            role = pick(useCases.roles.list(actor), id);
        }
        auto permissions = useCases.roles.listPermissions(actor);
        renderPage!("role_form.dt", page, role, permissions)(response);
    }

    static RoleRequest roleRequest(Request request) @safe {
        return RoleRequest(field(request, "name"), field(request, "description"), fields(request, "permissions"));
    }

    void createRole(Page page, Principal actor, Request request, Response response) @safe {
        useCases.roles.create(actor, roleRequest(request));
        renderRoles(page, actor, response, "saved");
    }

    void updateRole(Page page, Principal actor, Request request, Response response) @safe {
        useCases.roles.update(actor, request.params["id"], roleRequest(request));
        if (actor.user.roleIds.canFind(request.params["id"])) {
            // The own permissions changed, and with them the navigation.
            response.headers["HX-Refresh"] = "true";
            response.writeBody("", "text/html; charset=UTF-8");
        } else {
            renderRoles(page, actor, response, "saved");
        }
    }

    void deleteRole(Page page, Principal actor, Request request, Response response) @safe {
        useCases.roles.remove(actor, request.params["id"]);
        renderRoles(page, actor, response, "deleted");
    }

    /* ---- tenants ---- */

    void showTenants(Page page, Principal actor, Request request, Response response) @safe {
        auto tenants = useCases.tenants.list(actor);
        renderPage!("tenants.dt", page, tenants)(response);
    }

    void renderTenants(Page page, Principal actor, Response response) @safe {
        page.notice = page.t("saved");
        auto tenants = useCases.tenants.list(actor);
        renderPage!("tenants_content.dt", page, tenants)(response);
    }

    /// For new tenants as well, which have no id yet.
    void editTenant(Page page, Principal actor, Request request, Response response) @safe {
        Tenant tenant;
        auto id = request.params.get("id", "");
        auto tenants = useCases.tenants.list(actor);
        if (id.length > 0) {
            tenant = pick(tenants, id);
        }
        renderPage!("tenant_form.dt", page, tenant)(response);
    }

    void createTenant(Page page, Principal actor, Request request, Response response) @safe {
        useCases.tenants.create(actor, CreateTenantRequest(field(request, "name"), field(request, "displayName"),
            field(request, "adminUsername"), field(request, "adminPassword")));
        renderTenants(page, actor, response);
    }

    void updateTenant(Page page, Principal actor, Request request, Response response) @safe {
        useCases.tenants.update(actor, request.params["id"], UpdateTenantRequest(field(request, "displayName"),
            isChecked(request, "active")));
        renderTenants(page, actor, response);
    }

    /* ---- own account ---- */

    void showProfile(Page page, Principal actor, Request request, Response response) @safe {
        renderPage!("profile.dt", page)(response);
    }

    void updateProfile(Page page, Principal actor, Request request, Response response) @safe {
        useCases.profile.updateProfile(actor, UpdateProfileRequest(field(request, "displayName"),
            field(request, "email")));
        leaveTo(response, "/profile?saved=1");
    }

    void showSettings(Page page, Principal actor, Request request, Response response) @safe {
        auto themes = themeChoices(page.profile.settings.theme);
        renderPage!("settings.dt", page, themes)(response);
    }

    void updateSettings(Page page, Principal actor, Request request, Response response) @safe {
        auto profile = useCases.profile.updateSettings(actor, UpdateSettingsRequest(field(request, "language"),
            field(request, "theme"), isChecked(request, "notificationsEnabled")));
        remember(response, languageCookie, profile.settings.language);
        leaveTo(response, "/settings?saved=1");
    }

    void showPassword(Page page, Principal actor, Request request, Response response) @safe {
        renderPage!("password.dt", page)(response);
    }

    void changePassword(Page page, Principal actor, Request request, Response response) @safe {
        if (field(request, "newPassword") != field(request, "repeatPassword")) {
            throw new ValidationException("passwords_differ", "the two new passwords are not the same");
        }
        useCases.authentication.changePassword(actor, ChangePasswordRequest(field(request, "currentPassword"),
            field(request, "newPassword")));
        leaveTo(response, "/?passwordChanged=1");
    }

    /* ---- notifications ---- */

    void showNotifications(Page page, Principal actor, Request request, Response response) @safe {
        page.notifications = useCases.notifications.list(actor);
        renderPage!("notifications.dt", page)(response);
    }

    void markAllRead(Page page, Principal actor, Request request, Response response) @safe {
        useCases.notifications.markAllRead(actor);
        showNotifications(page, actor, request, response);
    }

    void markRead(Page page, Principal actor, Request request, Response response) @safe {
        useCases.notifications.markRead(actor, request.params["id"]);
        showNotifications(page, actor, request, response);
    }

    void deleteNotification(Page page, Principal actor, Request request, Response response) @safe {
        useCases.notifications.remove(actor, request.params["id"]);
        showNotifications(page, actor, request, response);
    }

    /* ---- requests ---- */

    void route(URLRouter router, HTTPMethod method, string path, string key, Handler handler,
        Access access = Access.signedIn) @safe {
        router.match(method, path, (HTTPServerRequest request, HTTPServerResponse response) @safe {
            response.headers["Cache-Control"] = "no-store";
            auto page = new Page(texts, key, languageOf(request));
            page.storage = settings.storage;
            page.hasUi5 = settings.frontendDir.length > 0;
            page.navigationOpen = request.cookies.get(navigationCookie, "open") != "closed";
            page.asideOpen = request.cookies.get(asideCookie, "closed") == "open";
            try {
                // Other origins cannot send a custom header without a CORS preflight, which is never granted.
                if (method != HTTPMethod.GET && !isHtmx(request)) {
                    throw new ForbiddenException("csrf_header_missing", "header HX-Request is required");
                }
                if (method == HTTPMethod.POST) {
                    // Receive the input first: afterwards the user is checked and nothing else has to be waited for.
                    request.form;
                }
                auto actor = signIn(page, request, access);
                if (page.ready && !isHtmx(request)) {
                    page.notifications = useCases.notifications.list(actor);
                    page.notice = noticeOf(page, request);
                }
                handler(page, actor, request, response);
            } catch (BigQueryException e) {
                if (cast(StorageException) e) {
                    logError("%s %s: %s", method, path, e.msg);
                }
                showError(page, request, response, e.code, statusOf(e));
            } catch (HTTPStatusException e) {
                showError(page, request, response, e.status == 413 ? "request_too_large" : "invalid_request", e.status);
            } catch (Exception e) {
                logError("%s %s failed: %s", method, path, e.msg);
                showError(page, request, response, "internal_error", 500);
            }
        });
    }

    /// Returns an empty principal if nobody is signed in and the page allows that.
    Principal signIn(Page page, Request request, Access access) @safe {
        Principal actor;
        try {
            actor = useCases.authentication.authenticate(request.sessionToken);
        } catch (UnauthenticatedException e) {
            if (access == Access.everybody) {
                return actor;
            }
            throw e;
        }
        page.signedIn = true;
        page.profile = useCases.profile.get(actor);
        page.language = page.profile.settings.language;
        if (actor.user.mustChangePassword && access == Access.signedIn) {
            throw new ForbiddenException("password_change_required", "change your password first");
        }
        return actor;
    }

    void showError(Page page, Request request, Response response, string code, int status) @safe {
        if (code == "not_authenticated") {
            auto isPage = request.method == HTTPMethod.GET && !isHtmx(request);
            leave(request, response, isPage && request.requestURI != "/"
                ? "/login?next=" ~ encodeComponent(request.requestURI) : "/login");
            return;
        }
        if (code == "password_change_required") {
            leave(request, response, "/password");
            return;
        }
        auto message = page.find("error." ~ code, page.t("error.internal_error"));
        response.statusCode = status;
        if (isHtmx(request)) {
            response.headers["HX-Retarget"] = "#alert";
            response.headers["HX-Reswap"] = "innerHTML";
            renderPage!("alert.dt", message)(response);
        } else {
            page.key = status == 404 ? "pageNotFound" : page.key;
            renderPage!("error.dt", page, message)(response);
        }
    }

    static void leave(Request request, Response response, string path) @safe {
        if (isHtmx(request)) {
            leaveTo(response, path);
        } else {
            response.redirect(path);
        }
    }

    /// Lets htmx load another page completely.
    static void leaveTo(Response response, string path) @safe {
        response.headers["HX-Redirect"] = path;
        response.writeBody("", "text/html; charset=UTF-8");
    }

    static string noticeOf(Page page, Request request) @safe {
        if (request.query.get("saved", "") == "1") {
            return page.t("saved");
        }
        return request.query.get("passwordChanged", "") == "1" ? page.t("passwordChanged") : "";
    }

    static bool isHtmx(Request request) @safe {
        return request.headers.get("HX-Request", "") == "true";
    }

    static string languageOf(Request request) @safe {
        auto remembered = request.cookies.get(languageCookie, "");
        return remembered.isSupportedLanguage
            ? remembered : preferredLanguage(request.headers.get("Accept-Language", ""));
    }

    void remember(Response response, string name, string value) @safe {
        auto cookie = response.setCookie(name, value, "/");
        cookie.maxAge = 365.days.total!"seconds";
        cookie.httpOnly = true;
        cookie.secure = settings.cookieSecure;
        cookie.sameSite = Cookie.SameSite.lax;
    }

    static string field(Request request, string name) @safe {
        return request.form.get(name, "");
    }

    static string[] fields(Request request, string name) @safe {
        return request.form.getAll(name).dup;
    }

    static bool isChecked(Request request, string name) @safe {
        return field(request, name).length > 0;
    }

    static uint number(Request request, string name) @safe {
        try {
            return field(request, name).to!uint;
        } catch (ConvException) {
            throw new ValidationException("invalid_request", name ~ " is not a number");
        }
    }

    static T pick(T)(T[] entities, string id) @safe {
        auto found = entities.find!(entity => entity.id == id);
        if (found.empty) {
            throw new NotFoundException("not_found", T.stringof ~ " not found");
        }
        return found.front;
    }
}

/// Diet templates are not marked as safe, but only read the values passed to them.
private void renderPage(string file, ALIASES...)(HTTPServerResponse response) @trusted {
    response.render!(file, ALIASES);
}
