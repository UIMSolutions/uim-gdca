module app;

import std.process : environment;
import vibe.vibe;

import uim.gdc.observability;
import uim.gdc.observability.apis.api : IObservabilityApi, ObservabilityApi;
import uim.gdc.observability.helpers.helper : envOrDefault, envPort;

void main() {
    auto settings = new HTTPServerSettings;
    settings.port = envPort();
    settings.bindAddresses = [envOrDefault("BIND", "0.0.0.0")];

    auto router = new URLRouter;
    router.registerRestInterface(new ObservabilityApi(new ObservabilityStore));

    listenHTTP(settings, router);
    logInfo("uim-gdc-observability listening on %s:%s", settings.bindAddresses[0], settings.port);
    runApplication();
}
