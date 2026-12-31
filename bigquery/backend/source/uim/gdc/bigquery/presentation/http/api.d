module uim.gdc.bigquery.presentation.http.api;

import std.algorithm.searching : startsWith;

import vibe.core.log : logError;
import vibe.data.json;
import vibe.http.common : Cookie, HTTPMethod, HTTPStatusException;
import vibe.http.router : URLRouter;
import vibe.http.server : HTTPServerRequest, HTTPServerResponse;

import uim.gdc.bigquery.application;
import uim.gdc.bigquery.domain;

struct ApiServices {
    AuthenticationService authentication;
    ProfileService profile;
    CatalogService catalog;
    QueryService queries;
    UserManagementService users;
    RoleManagementService roles;
    TenantManagementService tenants;
    NotificationService notifications;
    SearchService search;
}

/**
 * JSON API under `/v1`.
 *
 * Callers authenticate with the session cookie set by `/v1/auth/login` (browsers)
 * or a bearer token from `/v1/auth/token` (other clients).
 */
class BigQueryApi {
private:
    enum cookieName = "gdc_bigquery_session";

    alias Handler = Json delegate(Principal actor, HTTPServerRequest request) @safe;
    alias RawHandler = void delegate(HTTPServerRequest request, HTTPServerResponse response) @safe;

    ApiServices services;
    bool cookieSecure;

public:
    this(ApiServices services, bool cookieSecure) @safe {
        this.services = services;
        this.cookieSecure = cookieSecure;
    }

    void register(URLRouter router) @safe {
        with (HTTPMethod) {
            route(router, GET, "/healthz", (request, response) @safe {
                response.writeJsonBody(["status": "ok", "service": "gdc-bigquery-service"]);
            });

            route(router, POST, "/v1/auth/login", (request, response) @safe {
                requireSameOrigin(request);
                auto result = login(request);
                setSessionCookie(response, result.token);
                response.writeJsonBody(result.profile);
            });
            route(router, POST, "/v1/auth/token", (request, response) @safe {
                auto result = login(request);
                response.writeJsonBody(["token": Json(result.token), "expiresAt": Json(result.expiresAt)]);
            });
            route(router, POST, "/v1/auth/logout", (request, response) @safe {
                services.authentication.logout(authenticate(request));
                setSessionCookie(response, null);
                response.writeJsonBody(done());
            });

            // Available even while the password has to be changed.
            secured(router, GET, "/v1/me", (actor, request) @safe => json(services.profile.get(actor)), true);
            secured(router, POST, "/v1/me/password", (actor, request) @safe {
                services.authentication.changePassword(actor, parse!ChangePasswordRequest(request));
                return done();
            }, true);
            secured(router, PUT, "/v1/me/settings", (actor, request) @safe =>
                json(services.profile.updateSettings(actor, parse!UpdateSettingsRequest(request))), true);

            secured(router, PUT, "/v1/me/profile", (actor, request) @safe =>
                json(services.profile.updateProfile(actor, parse!UpdateProfileRequest(request))));

            secured(router, GET, "/v1/datasets", (actor, request) @safe =>
                json(services.catalog.listDatasets(actor)));
            secured(router, POST, "/v1/datasets", (actor, request) @safe =>
                json(services.catalog.createDataset(actor, parseWithDefaults!CreateDatasetRequest(request))));
            secured(router, DELETE, "/v1/datasets/:id", (actor, request) @safe {
                services.catalog.deleteDataset(actor, request.params["id"]);
                return done();
            });
            secured(router, GET, "/v1/tables", (actor, request) @safe =>
                json(services.catalog.listTables(actor, request.query.get("datasetId", ""))));
            secured(router, POST, "/v1/tables", (actor, request) @safe =>
                json(services.catalog.createTable(actor, parseWithDefaults!CreateTableRequest(request))));
            secured(router, DELETE, "/v1/tables/:id", (actor, request) @safe {
                services.catalog.deleteTable(actor, request.params["id"]);
                return done();
            });

            secured(router, POST, "/v1/jobs/query", (actor, request) @safe =>
                json(services.queries.run(actor, parseWithDefaults!QueryRequest(request))));
            secured(router, GET, "/v1/jobs", (actor, request) @safe => json(services.queries.list(actor)));
            secured(router, GET, "/v1/jobs/:id", (actor, request) @safe =>
                json(services.queries.get(actor, request.params["id"])));

            secured(router, GET, "/v1/users", (actor, request) @safe => json(services.users.list(actor)));
            secured(router, POST, "/v1/users", (actor, request) @safe =>
                json(services.users.create(actor, parseWithDefaults!CreateUserRequest(request))));
            secured(router, PUT, "/v1/users/:id", (actor, request) @safe =>
                json(services.users.update(actor, request.params["id"], parse!UpdateUserRequest(request))));
            secured(router, DELETE, "/v1/users/:id", (actor, request) @safe {
                services.users.remove(actor, request.params["id"]);
                return done();
            });
            secured(router, POST, "/v1/users/:id/password", (actor, request) @safe {
                services.users.resetPassword(actor, request.params["id"], parse!ResetPasswordRequest(request));
                return done();
            });

            secured(router, GET, "/v1/permissions", (actor, request) @safe =>
                json(services.roles.listPermissions(actor)));
            secured(router, GET, "/v1/roles", (actor, request) @safe => json(services.roles.list(actor)));
            secured(router, POST, "/v1/roles", (actor, request) @safe =>
                json(services.roles.create(actor, parseWithDefaults!RoleRequest(request))));
            secured(router, PUT, "/v1/roles/:id", (actor, request) @safe =>
                json(services.roles.update(actor, request.params["id"], parse!RoleRequest(request))));
            secured(router, DELETE, "/v1/roles/:id", (actor, request) @safe {
                services.roles.remove(actor, request.params["id"]);
                return done();
            });

            secured(router, GET, "/v1/tenants", (actor, request) @safe => json(services.tenants.list(actor)));
            secured(router, POST, "/v1/tenants", (actor, request) @safe =>
                json(services.tenants.create(actor, parseWithDefaults!CreateTenantRequest(request))));
            secured(router, PUT, "/v1/tenants/:id", (actor, request) @safe =>
                json(services.tenants.update(actor, request.params["id"], parse!UpdateTenantRequest(request))));

            secured(router, GET, "/v1/notifications", (actor, request) @safe =>
                json(services.notifications.list(actor)));
            secured(router, POST, "/v1/notifications/read-all", (actor, request) @safe {
                services.notifications.markAllRead(actor);
                return done();
            });
            secured(router, POST, "/v1/notifications/:id/read", (actor, request) @safe {
                services.notifications.markRead(actor, request.params["id"]);
                return done();
            });
            secured(router, DELETE, "/v1/notifications/:id", (actor, request) @safe {
                services.notifications.remove(actor, request.params["id"]);
                return done();
            });

            secured(router, GET, "/v1/search", (actor, request) @safe =>
                json(services.search.search(actor, request.query.get("q", ""))));
        }
    }

private:
    /// Registers a handler and translates its exceptions into JSON errors.
    void route(URLRouter router, HTTPMethod method, string path, RawHandler handler) @safe {
        router.match(method, path, (HTTPServerRequest request, HTTPServerResponse response) @safe {
            response.headers["Cache-Control"] = "no-store";
            try {
                handler(request, response);
            } catch (BigQueryException e) {
                writeError(response, statusOf(e), e.code, e.msg);
            } catch (HTTPStatusException e) {
                writeError(response, e.status, e.status == 413 ? "request_too_large" : "invalid_request", e.msg);
            } catch (Exception e) {
                logError("%s %s failed: %s", method, path, e.msg);
                writeError(response, 500, "internal_error", "internal error");
            }
        });
    }

    /// Registers a handler for signed-in callers.
    void secured(URLRouter router, HTTPMethod method, string path, Handler handler,
        bool duringPasswordChange = false) @safe {
        route(router, method, path, (request, response) @safe {
            auto actor = authenticate(request);
            if (actor.user.mustChangePassword && !duringPasswordChange) {
                throw new ForbiddenException("password_change_required", "change your password first");
            }
            response.writeJsonBody(handler(actor, request));
        });
    }

    LoginResult login(HTTPServerRequest request) @safe {
        return services.authentication.login(parse!LoginRequest(request), request.clientAddress.toAddressString());
    }

    Principal authenticate(HTTPServerRequest request) @safe {
        enum scheme = "Bearer ";
        auto authorization = request.headers.get("Authorization", "");
        if (authorization.startsWith(scheme)) {
            return services.authentication.authenticate(authorization[scheme.length .. $]);
        }
        if (request.method != HTTPMethod.GET) {
            requireSameOrigin(request);
        }
        return services.authentication.authenticate(request.cookies.get(cookieName, ""));
    }

    /// CSRF protection: other origins cannot send a custom header without a CORS preflight, which is never granted.
    static void requireSameOrigin(HTTPServerRequest request) @safe {
        if (request.headers.get("X-Requested-With", "") != "XMLHttpRequest") {
            throw new ForbiddenException("csrf_header_missing", "header X-Requested-With: XMLHttpRequest is required");
        }
    }

    /// Without a token the cookie is deleted.
    void setSessionCookie(HTTPServerResponse response, string token) @safe {
        auto cookie = response.setCookie(cookieName, token, "/");
        cookie.httpOnly = true;
        cookie.secure = cookieSecure;
        cookie.sameSite = Cookie.SameSite.strict;
    }

    static int statusOf(BigQueryException error) @safe {
        if (cast(ValidationException) error) return 400;
        if (cast(UnauthenticatedException) error) return 401;
        if (cast(ForbiddenException) error) return 403;
        if (cast(NotFoundException) error) return 404;
        if (cast(ConflictException) error) return 409;
        if (cast(TooManyAttemptsException) error) return 429;
        return 500;
    }

    static void writeError(HTTPServerResponse response, int status, string code, string message) @safe {
        response.statusCode = status;
        response.writeJsonBody(["code": code, "statusMessage": message]);
    }

    static Json json(T)(T value) @safe {
        return serializeToJson(value);
    }

    static Json done() @safe {
        return Json(["status": Json("ok")]);
    }

    static Json bodyOf(HTTPServerRequest request) @safe {
        Json content;
        try {
            content = request.json;
        } catch (JSONException e) {
            throw new ValidationException("invalid_request", "the request body is not valid JSON");
        }
        if (content.type != Json.Type.object) {
            throw new ValidationException("invalid_request", "a JSON object is required");
        }
        return content;
    }

    /// All fields are required.
    static T parse(T)(HTTPServerRequest request) @safe {
        return convert!T(bodyOf(request));
    }

    /// Omitted fields keep the default of the request type.
    static T parseWithDefaults(T)(HTTPServerRequest request) @safe {
        auto merged = serializeToJson(T.init);
        foreach (string key, value; bodyOf(request).byKeyValue) {
            merged[key] = value;
        }
        return convert!T(merged);
    }

    /// Missing fields and wrong types are the caller's mistake, whatever exception reports them.
    static T convert(T)(Json content) @safe {
        try {
            return deserializeJson!T(content);
        } catch (Exception e) {
            throw new ValidationException("invalid_request", e.msg);
        }
    }
}
