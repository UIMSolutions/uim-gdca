module app;

import vibe.vibe;

import uim.gdc.storagetransfer;
import uim.gdc.storagetransfer.apis.api : IStorageTransferApi, StorageTransferApi;
import uim.gdc.storagetransfer.helpers.helper : envOrDefault, envPort;

void main() {
    auto settings = new HTTPServerSettings;
    settings.port = envPort();
    settings.bindAddresses = [envOrDefault("BIND", "0.0.0.0")];

    auto router = new URLRouter;
    router.registerRestInterface(new StorageTransferApi(new StorageTransferStore));

    listenHTTP(settings, router);
    logInfo("uim-gdc-storagetransfer listening on %s:%s", settings.bindAddresses[0], settings.port);
    runApplication();
}
