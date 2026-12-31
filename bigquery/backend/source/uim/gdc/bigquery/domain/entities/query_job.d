module uim.gdc.bigquery.domain.entities.query_job;

/// A finished query with its result.
struct QueryJob {
    enum done = "DONE";

    string id;
    string tenantId;
    string sql;
    bool useLegacySql;
    uint maxResults;
    string state;
    ulong totalBytesProcessed;
    ulong totalRows;
    string[] columns;
    string[][] rows;
    /// User name of the person or program that ran the query.
    string createdBy;
    string createdAt;
    string updatedAt;

    string partition() const @safe pure nothrow {
        return tenantId;
    }
}
