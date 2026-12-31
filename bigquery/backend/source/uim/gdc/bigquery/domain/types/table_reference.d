module uim.gdc.bigquery.domain.types.table_reference;

/// A table as named in a query: `dataset.table`.
struct TableReference {
    string dataset;
    string table;
}
