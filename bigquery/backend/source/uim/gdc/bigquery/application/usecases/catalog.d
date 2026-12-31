module uim.gdc.bigquery.application.usecases.catalog;

import std.algorithm.iteration : filter;
import std.algorithm.searching : any;
import std.algorithm.sorting : sort;
import std.array : array;
import std.string : toUpper;
import std.uni : sicmp;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.services.notifier;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// Datasets and their tables.
class CatalogService : ICatalog {
private:
    enum maxSchemaLength = 100_000;

    IRepository!Dataset datasets;
    IRepository!Table tables;
    Notifier notifier;
    IClock clock;
    IIdentifierGenerator identifiers;

    Table[] tablesOf(string tenantId, string datasetId) @safe {
        return tables.list(tenantId).filter!(table => table.datasetId == datasetId).array;
    }

public:
    this(IRepository!Dataset datasets, IRepository!Table tables, Notifier notifier, IClock clock,
        IIdentifierGenerator identifiers) @safe {
        this.datasets = datasets;
        this.tables = tables;
        this.notifier = notifier;
        this.clock = clock;
        this.identifiers = identifiers;
    }

    Dataset[] listDatasets(Principal actor) @safe {
        actor.require(Permission.datasetRead);
        auto result = datasets.list(actor.tenantId);
        result.sort!((a, b) => sicmp(a.name, b.name) < 0);
        return result;
    }

    Dataset createDataset(Principal actor, CreateDatasetRequest request) @safe {
        actor.require(Permission.datasetWrite);
        auto name = requireIdentifier(request.name);
        auto location = limitText(request.location, "location").toUpper();
        if (datasets.list(actor.tenantId).any!(dataset => sicmp(dataset.name, name) == 0)) {
            throw new ConflictException("dataset_exists", "dataset already exists");
        }

        auto now = clock.nowIso8601();
        auto dataset = Dataset(identifiers.generate(), actor.tenantId, name,
            location.length > 0 ? location : "EU", now, now);
        datasets.save(dataset);
        notifier.notifyHolders(actor, Permission.datasetRead, NotificationType.datasetCreated, name);
        return dataset;
    }

    /// Only empty datasets can be deleted, so that nobody loses tables by accident.
    void deleteDataset(Principal actor, string id) @safe {
        actor.require(Permission.datasetWrite);
        auto dataset = datasets.get(actor.tenantId, id);
        if (tablesOf(actor.tenantId, id).length > 0) {
            throw new ConflictException("dataset_not_empty", "the dataset still contains tables");
        }
        datasets.remove(actor.tenantId, id);
        notifier.notifyHolders(actor, Permission.datasetRead, NotificationType.datasetDeleted, dataset.name);
    }

    /// Without a dataset id, the tables of all datasets.
    Table[] listTables(Principal actor, string datasetId = "") @safe {
        actor.require(Permission.tableRead);
        Table[] result;
        if (datasetId.length > 0) {
            datasets.get(actor.tenantId, datasetId);
            result = tablesOf(actor.tenantId, datasetId);
        } else {
            result = tables.list(actor.tenantId);
        }
        result.sort!((a, b) => sicmp(a.name, b.name) < 0);
        return result;
    }

    Table createTable(Principal actor, CreateTableRequest request) @safe {
        actor.require(Permission.tableWrite);
        auto name = requireIdentifier(request.name);
        auto schema = requireText(request.schema, "schema", maxSchemaLength);
        datasets.get(actor.tenantId, request.datasetId);
        if (tablesOf(actor.tenantId, request.datasetId).any!(table => sicmp(table.name, name) == 0)) {
            throw new ConflictException("table_exists", "table already exists in dataset");
        }

        auto now = clock.nowIso8601();
        auto table = Table(identifiers.generate(), actor.tenantId, request.datasetId, name, schema, now, now);
        tables.save(table);
        return table;
    }

    void deleteTable(Principal actor, string id) @safe {
        actor.require(Permission.tableWrite);
        auto table = tables.get(actor.tenantId, id);
        tables.remove(actor.tenantId, id);
        notifier.notifyHolders(actor, Permission.tableRead, NotificationType.tableDeleted, table.name);
    }
}
