module uim.gdc.bigquery.infrastructure.clients.simulated_query_engine;

import std.algorithm.comparison : min;

import uim.gdc.bigquery.ports.gateways.query_engine;

/// Returns fixed sample rows. Replace it with an adapter for a real SQL engine.
class SimulatedQueryEngine : IQueryEngine {
    QueryResult execute(string tenantId, string sql, bool useLegacySql, uint maxResults) @safe {
        auto rows = [
            ["row-1", "simulated", "gdc-bigquery-service"],
            ["row-2", "simulated", sql]
        ];
        return QueryResult(["id", "source", "payload"], rows[0 .. min(maxResults, rows.length)], sql.length * 42UL);
    }
}
