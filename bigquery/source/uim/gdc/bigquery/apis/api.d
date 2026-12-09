module uim.gdc.bigquery.api.api;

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
        Json payload = Json.emptyObject;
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