module uim.gdc.bigquery.application.usecases.queries;

import std.algorithm.comparison : min;
import std.algorithm.iteration : map;
import std.algorithm.searching : any, find;
import std.algorithm.sorting : sort;
import std.array : array, empty, front;
import std.uni : sicmp;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.application.services.removal;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// Runs queries and keeps the most recent ones with their results.
class QueryService : IQueries {
private:
    enum maxSqlLength = 1024 * 1024;
    enum defaultMaxResults = 100;
    enum maxMaxResults = 10_000;

    IRepository!Dataset datasets;
    IRepository!Table tables;
    IRepository!QueryJob jobs;
    IQueryEngine engine;
    IClock clock;
    IIdentifierGenerator identifiers;
    size_t maxJobs;

    void requireTables(Principal actor, TableReference[] references) @safe {
        if (references.length == 0) {
            return;
        }
        actor.require(Permission.tableRead);
        auto tenantDatasets = datasets.list(actor.tenantId);
        auto tenantTables = tables.list(actor.tenantId);
        foreach (reference; references) {
            auto dataset = tenantDatasets.find!(candidate => sicmp(candidate.name, reference.dataset) == 0);
            if (dataset.empty) {
                throw new ValidationException("query_dataset_not_found",
                    "dataset not found: " ~ reference.dataset);
            }
            auto datasetId = dataset.front.id;
            if (!tenantTables.any!(table => table.datasetId == datasetId
                && sicmp(table.name, reference.table) == 0)) {
                throw new ValidationException("query_table_not_found",
                    "table not found: " ~ reference.dataset ~ "." ~ reference.table);
            }
        }
    }

    /// Makes room for one more job by removing the oldest ones.
    void prune(string tenantId) @safe {
        auto existing = jobs.list(tenantId);
        if (existing.length < maxJobs) {
            return;
        }
        existing.sort!((a, b) => a.createdAt < b.createdAt);
        foreach (outdated; existing[0 .. $ - (maxJobs - 1)]) {
            jobs.removeIfPresent(tenantId, outdated.id);
        }
    }

public:
    this(IRepository!Dataset datasets, IRepository!Table tables, IRepository!QueryJob jobs, IQueryEngine engine,
        IClock clock, IIdentifierGenerator identifiers, size_t maxJobs = 1000) @safe {
        assert(maxJobs > 0);
        this.datasets = datasets;
        this.tables = tables;
        this.jobs = jobs;
        this.engine = engine;
        this.clock = clock;
        this.identifiers = identifiers;
        this.maxJobs = maxJobs;
    }

    QueryJob run(Principal actor, QueryRequest request) @safe {
        actor.require(Permission.jobRun);
        auto sql = requireText(request.sql, "sql", maxSqlLength);
        requireTables(actor, referencedTables(sql, request.useLegacySql));
        auto maxResults = request.maxResults == 0 ? defaultMaxResults : min(request.maxResults, maxMaxResults);

        auto createdAt = clock.nowIso8601();
        auto result = engine.execute(actor.tenantId, sql, request.useLegacySql, maxResults);
        auto job = QueryJob(
            identifiers.generate(),
            actor.tenantId,
            sql,
            request.useLegacySql,
            maxResults,
            QueryJob.done,
            result.bytesProcessed,
            result.rows.length,
            result.columns,
            result.rows,
            actor.user.username,
            createdAt,
            clock.nowIso8601()
        );
        prune(actor.tenantId);
        jobs.save(job);
        return job;
    }

    /// Newest first and without results; those are delivered by `get`.
    JobView[] list(Principal actor) @safe {
        actor.require(Permission.jobRead);
        auto result = jobs.list(actor.tenantId);
        result.sort!((a, b) => a.createdAt > b.createdAt);
        return result.map!(job => JobView.of(job)).array;
    }

    QueryJob get(Principal actor, string id) @safe {
        actor.require(Permission.jobRead);
        return jobs.get(actor.tenantId, id);
    }
}
