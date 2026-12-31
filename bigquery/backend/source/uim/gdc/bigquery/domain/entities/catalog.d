module uim.gdc.bigquery.domain.entities.catalog;

struct Dataset {
    string id;
    string tenantId;
    string name;
    string location;
    string createdAt;
    string updatedAt;

    /// Repository partition: datasets are isolated per tenant.
    string partition() const @safe pure nothrow {
        return tenantId;
    }
}

struct Table {
    string id;
    string tenantId;
    string datasetId;
    string name;
    string schema;
    string createdAt;
    string updatedAt;

    string partition() const @safe pure nothrow {
        return tenantId;
    }
}
