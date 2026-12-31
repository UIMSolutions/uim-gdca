module uim.gdc.bigquery.domain.services.naming_policy;

import std.algorithm.searching : all;
import std.ascii : isAlphaNum;

import uim.gdc.bigquery.domain.exceptions.errors;
import uim.gdc.bigquery.domain.services.credential_policy : requireText;

/// Datasets and tables are addressed in SQL as `dataset.table`, so their names must be plain identifiers.
string requireIdentifier(string value) @safe {
    auto result = requireText(value, "name", 1024);
    if (!result.all!(c => c.isAlphaNum || c == '_')) {
        throw new ValidationException("invalid_name", "the name may only contain letters, digits and '_'");
    }
    return result;
}
