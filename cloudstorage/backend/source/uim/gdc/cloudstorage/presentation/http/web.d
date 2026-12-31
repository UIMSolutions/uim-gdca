module uim.gdc.cloudstorage.presentation.http.web;

import core.time : seconds;
import std.algorithm.searching : canFind, startsWith;

import vibe.http.fileserver : HTTPFileServerSettings, serveStaticFiles;
import vibe.http.router : URLRouter;
import vibe.http.server : HTTPServerRequest, HTTPServerRequestDelegateS, HTTPServerResponse;

/// Adds security headers to every response. Register before all other routes.
void registerSecurityHeaders(URLRouter router, string ui5Origin) @safe {
    // UI5 writes inline styles; scripts are restricted to this application and OpenUI5.
    auto policy = "default-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'"
        ~ "; script-src 'self' " ~ ui5Origin
        ~ "; style-src 'self' 'unsafe-inline' " ~ ui5Origin
        ~ "; font-src 'self' data: " ~ ui5Origin
        ~ "; img-src 'self' data: " ~ ui5Origin
        ~ "; connect-src 'self' " ~ ui5Origin;
    router.any("*", (HTTPServerRequest request, HTTPServerResponse response) @safe {
        response.headers["Content-Security-Policy"] = policy;
        response.headers["X-Content-Type-Options"] = "nosniff";
        response.headers["Referrer-Policy"] = "no-referrer";
    });
}

/// Serves the UI5 application. Register after the API routes.
void registerFrontend(URLRouter router, string directory) @safe {
    auto settings = new HTTPFileServerSettings;
    settings.maxAge = 0.seconds;
    auto files = serveStaticFiles(directory, settings);
    router.get("*", (HTTPServerRequest request, HTTPServerResponse response) @safe {
        // Development files are not part of the application.
        auto path = request.requestPath.toString();
        if (!path.startsWith("/test/") && !path.startsWith("/localService/")) {
            files(request, response);
        }
    });
}
