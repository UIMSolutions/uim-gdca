module uim.gdc.bigquery.ports.gateways.query_engine;

struct QueryResult {
    string[] columns;
    string[][] rows;
    ulong bytesProcessed;
}

/// Driven port for whatever executes SQL. Referenced tables have been checked before.
interface IQueryEngine {
    /// Returns at most `maxResults` rows. May suspend the calling fiber.
    QueryResult execute(string tenantId, string sql, bool useLegacySql, uint maxResults) @safe;
}
