module uim.gdc.bigquery.presentation.http.server;

import core.time : seconds;
import std.algorithm.searching : endsWith, startsWith;

import vibe.http.common : HTTPStatusException;
import vibe.http.fileserver : HTTPFileServerSettings, serveStaticFiles;
import vibe.http.router : URLRouter;
import vibe.http.server;
import vibe.stream.tls : TLSContextKind, createTLSContext;

import uim.gdc.bigquery.domain.enumerations.language;
import uim.gdc.bigquery.infrastructure.configuration.settings;
import uim.gdc.bigquery.ports.services.texts;
import uim.gdc.bigquery.presentation.http.use_cases;
import uim.gdc.bigquery.presentation.rest.api;
import uim.gdc.bigquery.presentation.web.pages;

private enum ui5Path = "/ui5";

HTTPListener startServer(Settings settings, UseCases useCases, ITexts texts) {
    auto server = new HTTPServerSettings;
    server.port = settings.port;
    server.bindAddresses = [settings.bind];
    server.maxRequestSize = settings.maxRequestBytes;
    if (settings.tlsCert.length > 0) {
        server.tlsContext = createTLSContext(TLSContextKind.server);
        server.tlsContext.useCertificateChainFile(settings.tlsCert);
        server.tlsContext.usePrivateKeyFile(settings.tlsKey);
    }
    server.errorPageHandler = (HTTPServerRequest request, HTTPServerResponse response, HTTPServerErrorInfo error) @safe {
        response.writeJsonBody(["code": error.code == 404 ? "not_found" : "invalid_request",
            "statusMessage": error.message]);
    };

    auto router = new URLRouter;
    registerSecurityHeaders(router, settings.ui5Origin);
    new BigQueryApi(useCases, settings.cookieSecure).register(router);
    new WebPages(useCases, texts, settings).register(router);
    if (settings.frontendDir.length > 0) {
        registerUi5(router, settings.frontendDir, texts);
    }
    // Last, because it catches everything else.
    router.get("*", serveStaticFiles(settings.publicDir, revalidated()));
    return listenHTTP(server, router);
}

private:

/// Adds security headers to every response. Register before all other routes.
void registerSecurityHeaders(URLRouter router, string ui5Origin) @safe {
    enum common = "; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'";
    enum pages = "default-src 'self'; img-src 'self' data:" ~ common;
    // UI5 writes inline styles; scripts are restricted to this application and OpenUI5.
    auto ui5 = "default-src 'none'"
        ~ "; script-src 'self' " ~ ui5Origin
        ~ "; style-src 'self' 'unsafe-inline' " ~ ui5Origin
        ~ "; font-src 'self' data: " ~ ui5Origin
        ~ "; img-src 'self' data: " ~ ui5Origin
        ~ "; connect-src 'self' " ~ ui5Origin ~ common;
    router.any("*", (HTTPServerRequest request, HTTPServerResponse response) @safe {
        auto isUi5 = request.requestPath.toString().startsWith(ui5Path ~ "/");
        response.headers["Content-Security-Policy"] = isUi5 ? ui5 : pages;
        response.headers["X-Content-Type-Options"] = "nosniff";
        response.headers["Referrer-Policy"] = "no-referrer";
    });
}

/// The OpenUI5 application, with the texts it shares with the web pages.
void registerUi5(URLRouter router, string directory, ITexts texts) @safe {
    router.get(ui5Path, (HTTPServerRequest request, HTTPServerResponse response) @safe {
        response.redirect(ui5Path ~ "/");
    });
    router.get(ui5Path ~ "/i18n/:file", (HTTPServerRequest request, HTTPServerResponse response) @safe {
        enum prefix = "i18n_";
        enum suffix = ".properties";
        auto file = request.params["file"];
        string content;
        if (file == "i18n.properties") {
            content = texts.source(defaultLanguage);
        } else if (file.startsWith(prefix) && file.endsWith(suffix) && file.length > prefix.length + suffix.length) {
            auto language = file[prefix.length .. $ - suffix.length];
            // OpenUI5 has its own code for Norwegian Bokmål.
            content = texts.source(language == "no" ? "nb" : language);
        }
        if (content is null) {
            throw new HTTPStatusException(404);
        }
        response.headers["Cache-Control"] = "no-cache";
        response.writeBody(content, "text/plain; charset=UTF-8");
    });

    auto files = serveStaticFiles(directory, revalidated(ui5Path));
    router.get(ui5Path ~ "/*", (HTTPServerRequest request, HTTPServerResponse response) @safe {
        // Development files are not part of the application.
        if (!request.requestPath.toString().startsWith(ui5Path ~ "/test/")) {
            files(request, response);
        }
    });
}

/// Browsers ask every time whether a file has changed.
HTTPFileServerSettings revalidated(string prefix = "") @safe {
    auto settings = new HTTPFileServerSettings;
    settings.maxAge = 0.seconds;
    if (prefix.length > 0) {
        settings.serverPathPrefix = prefix;
    }
    return settings;
}
