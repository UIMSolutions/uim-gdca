module uim.gdc.bigquery.application.usecases.search;

import std.algorithm.searching : canFind;
import std.algorithm.sorting : sort;
import std.array : join, split;
import std.conv : to;
import std.range : take, walkLength;
import std.string : strip;
import std.uni : toLower;

import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.application.services.identity_directory;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// Central search over everything the caller may read in their tenant.
class SearchService : ISearch {
private:
    enum minQueryLength = 2;
    enum maxHitsPerType = 20;
    enum maxTitleLength = 80;

    IRepository!Dataset datasets;
    IRepository!Table tables;
    IRepository!QueryJob jobs;
    IdentityDirectory directory;

    /// The query on one line, cut between characters.
    static string shorten(string sql) @safe {
        auto line = sql.split.join(" ");
        return line.walkLength > maxTitleLength ? line.take(maxTitleLength).to!string ~ "…" : line;
    }

public:
    this(IRepository!Dataset datasets, IRepository!Table tables, IRepository!QueryJob jobs,
        IdentityDirectory directory) @safe {
        this.datasets = datasets;
        this.tables = tables;
        this.jobs = jobs;
        this.directory = directory;
    }

    SearchHit[] search(Principal actor, string query) @safe {
        auto needle = query.strip().toLower();
        SearchHit[] hits;
        if (needle.length < minQueryLength) {
            return hits;
        }

        size_t[string] hitsPerType;
        void offer(SearchHit hit, string[] texts...) @safe {
            if (hitsPerType.get(hit.type, 0) >= maxHitsPerType) {
                return;
            }
            foreach (text; texts) {
                if (text.toLower().canFind(needle)) {
                    hits ~= hit;
                    hitsPerType[hit.type]++;
                    return;
                }
            }
        }

        auto tenantId = actor.tenantId;
        auto tenantDatasets = datasets.list(tenantId);
        if (actor.can(Permission.datasetRead)) {
            foreach (dataset; tenantDatasets) {
                offer(SearchHit("dataset", dataset.id, dataset.name, dataset.location), dataset.name);
            }
        }
        if (actor.can(Permission.tableRead)) {
            string[string] datasetNames;
            foreach (dataset; tenantDatasets) {
                datasetNames[dataset.id] = dataset.name;
            }
            foreach (table; tables.list(tenantId)) {
                offer(SearchHit("table", table.id, table.name, datasetNames.get(table.datasetId, ""),
                    table.datasetId), table.name, table.schema);
            }
        }
        if (actor.can(Permission.jobRead)) {
            auto recent = jobs.list(tenantId);
            recent.sort!((a, b) => a.createdAt > b.createdAt);
            foreach (job; recent) {
                offer(SearchHit("job", job.id, shorten(job.sql), job.createdBy), job.sql);
            }
        }
        if (actor.can(Permission.userRead)) {
            foreach (user; directory.users.list(tenantId)) {
                offer(SearchHit("user", user.id, user.displayName, user.username),
                    user.displayName, user.username, user.email);
            }
        }
        if (actor.can(Permission.roleRead)) {
            foreach (role; directory.roles.list(tenantId)) {
                offer(SearchHit("role", role.id, role.name, role.description), role.name);
            }
        }
        if (actor.isSystem && actor.can(Permission.tenantManage)) {
            foreach (tenant; directory.tenants.list(Tenant.allTenants)) {
                offer(SearchHit("tenant", tenant.id, tenant.displayName, tenant.name),
                    tenant.displayName, tenant.name);
            }
        }
        return hits;
    }
}
