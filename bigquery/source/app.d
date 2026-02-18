module app;

import std.array : array;
import std.conv : to;
import std.datetime.systime : Clock;
import std.exception : enforce;
import std.process : environment;
import std.string : strip, toLower;
import std.uuid : randomUUID;
import vibe.vibe;

struct CreateDatasetRequest {
    string name;
    string location = "EU";
}

struct DatasetMetadata {
    string id;
    string name;
    string location;
    string createdAt;
    string updatedAt;
}

struct CreateTableRequest {
    string datasetId;
    string name;
    string schema;
}

struct TableMetadata {
    string id;
    string datasetId;
    string name;
    string schema;
    string createdAt;
    string updatedAt;
}

struct QueryRequest {
    string sql;
    bool useLegacySql = false;
    uint maxResults = 100;
}

struct QueryJob {
    string id;
    string sql;
    bool useLegacySql;
    uint maxResults;
    string state;
    ulong totalBytesProcessed;
    ulong totalRows;
    string[] columns;
    string[][] rows;
    string createdAt;
    string updatedAt;
}

class BigQueryStore {
private:
    DatasetMetadata[string] datasets;
    TableMetadata[string] tables;
    QueryJob[string] jobs;

    static string nowIso8601() @safe {
        return Clock.currTime().toISOExtString();
    }

    string extractTableRef(string sql) @safe {
        auto normalized = sql.toLower().strip();
        auto marker = " from ";
        auto markerPos = normalized.indexOf(marker);
        if (markerPos < 0) {
            return "";
        }

        auto tokenStart = cast(size_t)markerPos + marker.length;
        if (tokenStart >= normalized.length) {
            return "";
        }

        auto tail = normalized[tokenStart .. $];
        auto endPos = tail.indexOf(" ");
        auto tableRef = endPos >= 0 ? tail[0 .. cast(size_t)endPos] : tail;
        return tableRef.strip();
    }

    void validateTableReference(string tableRef) @safe {
        if (tableRef.length == 0) {
            return;
        }

        auto dotPos = tableRef.indexOf(".");
        enforce(dotPos > 0 && cast(size_t)dotPos < tableRef.length - 1, "table reference must be dataset.table");

        auto datasetName = tableRef[0 .. cast(size_t)dotPos];
        auto tableName = tableRef[cast(size_t)dotPos + 1 .. $];

        bool datasetExists = false;
        foreach (dataset; datasets.byValue) {
            if (dataset.name.toLower() == datasetName) {
                datasetExists = true;
                break;
            }
        }
        enforce(datasetExists, "dataset not found for query table reference");

        bool tableExists = false;
        foreach (table; tables.byValue) {
            if (table.name.toLower() == tableName) {
                tableExists = true;
                break;
            }
        }
        enforce(tableExists, "table not found for query table reference");
    }

public:
    DatasetMetadata createDataset(CreateDatasetRequest request) @safe {
        enforce(request.name.length > 0, "name is required");

        foreach (dataset; datasets.byValue) {
            enforce(dataset.name.toLower() != request.name.toLower(), "dataset already exists");
        }

        auto item = DatasetMetadata(
            randomUUID().toString(),
            request.name,
            request.location.length > 0 ? request.location.toUpper() : "EU",
            nowIso8601(),
            nowIso8601()
        );

        datasets[item.id] = item;
        return item;
    }

    DatasetMetadata[] listDatasets() @safe {
        return datasets.byValue.array;
    }

    TableMetadata createTable(CreateTableRequest request) @safe {
        enforce(request.datasetId.length > 0, "datasetId is required");
        enforce(request.name.length > 0, "name is required");
        enforce(request.schema.length > 0, "schema is required");
        enforce(request.datasetId in datasets, "dataset not found");

        foreach (table; tables.byValue) {
            enforce(!(table.datasetId == request.datasetId && table.name.toLower() == request.name.toLower()), "table already exists in dataset");
        }

        auto item = TableMetadata(
            randomUUID().toString(),
            request.datasetId,
            request.name,
            request.schema,
            nowIso8601(),
            nowIso8601()
        );

        tables[item.id] = item;
        return item;
    }

    TableMetadata[] listTables() @safe {
        return tables.byValue.array;
    }

    QueryJob runQuery(QueryRequest request) @safe {
        enforce(request.sql.strip().length > 0, "sql is required");

        auto tableRef = extractTableRef(request.sql);
        validateTableReference(tableRef);

        auto rows = [
            ["row-1", "simulated", "gdc-bigquery-service"],
            ["row-2", "simulated", request.sql.strip()]
        ];

        auto columns = ["id", "source", "payload"];
        auto selectedMax = request.maxResults == 0 ? 100 : request.maxResults;
        auto limitedRows = rows[0 .. (selectedMax < rows.length ? selectedMax : rows.length)].array;

        auto item = QueryJob(
            randomUUID().toString(),
            request.sql.strip(),
            request.useLegacySql,
            selectedMax,
            "DONE",
            cast(ulong)request.sql.length * 42UL,
            cast(ulong)limitedRows.length,
            columns,
            limitedRows,
            nowIso8601(),
            nowIso8601()
        );

        jobs[item.id] = item;
        return item;
    }

    QueryJob[] listJobs() @safe {
        return jobs.byValue.array;
    }

    QueryJob getJob(string id) @safe {
        enforce(id in jobs, "job not found");
        return jobs[id];
    }
}

interface IBigQueryApi {
    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/datasets")
    DatasetMetadata createDataset(CreateDatasetRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/datasets")
    DatasetMetadata[] listDatasets() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/tables")
    TableMetadata createTable(CreateTableRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/tables")
    TableMetadata[] listTables() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/jobs/query")
    QueryJob query(QueryRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/jobs")
    QueryJob[] listJobs() @safe;

    @method(HTTPMethod.GET)
    @path("/v1/jobs/:id")
    QueryJob getJob(string _id) @safe;
}

class BigQueryApi : IBigQueryApi {
private:
    BigQueryStore store;

public:
    this(BigQueryStore bigQueryStore) @safe {
        store = bigQueryStore;
    }

    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe {
        Json payload;
        payload["status"] = "ok";
        payload["service"] = "gdc-bigquery-service";
        return payload;
    }

    @method(HTTPMethod.POST)
    @path("/v1/datasets")
    DatasetMetadata createDataset(CreateDatasetRequest request) @safe {
        try {
            return store.createDataset(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/datasets")
    DatasetMetadata[] listDatasets() @safe {
        return store.listDatasets();
    }

    @method(HTTPMethod.POST)
    @path("/v1/tables")
    TableMetadata createTable(CreateTableRequest request) @safe {
        try {
            return store.createTable(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/tables")
    TableMetadata[] listTables() @safe {
        return store.listTables();
    }

    @method(HTTPMethod.POST)
    @path("/v1/jobs/query")
    QueryJob query(QueryRequest request) @safe {
        try {
            return store.runQuery(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/jobs")
    QueryJob[] listJobs() @safe {
        return store.listJobs();
    }

    @method(HTTPMethod.GET)
    @path("/v1/jobs/:id")
    QueryJob getJob(string _id) @safe {
        try {
            return store.getJob(_id);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }
}

string envOrDefault(string key, string fallback) {
    auto value = environment.get(key, fallback);
    return value.length == 0 ? fallback : value;
}

ushort envPort() {
    try {
        return to!ushort(envOrDefault("PORT", "8080"));
    } catch (Exception) {
        return 8080;
    }
}

void main() {
    auto settings = new HTTPServerSettings;
    settings.port = envPort();
    settings.bindAddresses = [envOrDefault("BIND", "0.0.0.0")];

    auto router = new URLRouter;
    router.registerRestInterface(new BigQueryApi(new BigQueryStore));

    listenHTTP(settings, router);
    logInfo("gdc-bigquery-service listening on %s:%s", settings.bindAddresses[0], settings.port);
    runApplication();
}
