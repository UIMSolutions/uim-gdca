module uim.gdc.storagetransfer.apis.api;

import std.array : array;
import std.datetime.systime : Clock;
import std.exception : enforce;
import std.string : strip;
import std.uuid : randomUUID;
import vibe.vibe;

import uim.gdc.storagetransfer.models.transfer : StorageTransferJob, TransferStats;
import uim.gdc.storagetransfer.models.requests.transfer : CreateTransferRequest;

class StorageTransferStore {
private:
    StorageTransferJob[string] transfers;

    static string nowIso8601() @safe {
        return Clock.currTime().toISOExtString();
    }

public:
    StorageTransferJob createTransfer(CreateTransferRequest request) @safe {
        enforce(request.sourceUri.strip().length > 0, "sourceUri is required");
        enforce(request.destinationUri.strip().length > 0, "destinationUri is required");

        auto item = StorageTransferJob(
            randomUUID().toString(),
            request.sourceUri.strip(),
            request.destinationUri.strip(),
            request.overwrite,
            "PENDING",
            nowIso8601(),
            nowIso8601()
        );

        item.status = "RUNNING";
        item.status = "SUCCESS";
        item.updatedAt = nowIso8601();

        transfers[item.id] = item;
        return item;
    }

    StorageTransferJob[] listTransfers() @safe {
        return transfers.byValue.array;
    }

    StorageTransferJob getTransfer(string id) @safe {
        enforce(id in transfers, "transfer job not found");
        return transfers[id];
    }

    StorageTransferJob cancelTransfer(string id) @safe {
        enforce(id in transfers, "transfer job not found");

        auto item = transfers[id];
        enforce(item.status != "SUCCESS", "completed transfer job cannot be cancelled");

        item.status = "CANCELLED";
        item.updatedAt = nowIso8601();
        transfers[id] = item;
        return item;
    }

    TransferStats stats() @safe {
        ulong successCount = 0;
        ulong cancelledCount = 0;

        foreach (transfer; transfers.byValue) {
            if (transfer.status == "SUCCESS") {
                successCount++;
            } else if (transfer.status == "CANCELLED") {
                cancelledCount++;
            }
        }

        return TransferStats(cast(ulong)transfers.length, successCount, cancelledCount);
    }
}

interface IStorageTransferApi {
    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/transfers")
    StorageTransferJob createTransfer(CreateTransferRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/transfers")
    StorageTransferJob[] listTransfers() @safe;

    @method(HTTPMethod.GET)
    @path("/v1/transfers/:id")
    StorageTransferJob getTransfer(string _id) @safe;

    @method(HTTPMethod.POST)
    @path("/v1/transfers/:id/cancel")
    StorageTransferJob cancelTransfer(string _id) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/stats")
    TransferStats stats() @safe;
}

class StorageTransferApi : IStorageTransferApi {
private:
    StorageTransferStore store;

public:
    this(StorageTransferStore storageTransferStore) @safe {
        store = storageTransferStore;
    }

    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe {
        Json payload = Json.emptyObject;
        payload["status"] = "ok";
        payload["service"] = "uim-gdc-storagetransfer";
        return payload;
    }

    @method(HTTPMethod.POST)
    @path("/v1/transfers")
    StorageTransferJob createTransfer(CreateTransferRequest request) @safe {
        try {
            return store.createTransfer(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/transfers")
    StorageTransferJob[] listTransfers() @safe {
        return store.listTransfers();
    }

    @method(HTTPMethod.GET)
    @path("/v1/transfers/:id")
    StorageTransferJob getTransfer(string _id) @safe {
        try {
            return store.getTransfer(_id);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.POST)
    @path("/v1/transfers/:id/cancel")
    StorageTransferJob cancelTransfer(string _id) @safe {
        try {
            return store.cancelTransfer(_id);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/stats")
    TransferStats stats() @safe {
        return store.stats();
    }
}
