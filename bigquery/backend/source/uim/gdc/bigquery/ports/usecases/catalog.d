module uim.gdc.bigquery.ports.usecases.catalog;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Datasets and their tables.
interface ICatalog {
    Dataset[] listDatasets(Principal actor) @safe;
    Dataset createDataset(Principal actor, CreateDatasetRequest request) @safe;
    void deleteDataset(Principal actor, string id) @safe;
    Table[] listTables(Principal actor, string datasetId = "") @safe;
    Table createTable(Principal actor, CreateTableRequest request) @safe;
    void deleteTable(Principal actor, string id) @safe;
}
