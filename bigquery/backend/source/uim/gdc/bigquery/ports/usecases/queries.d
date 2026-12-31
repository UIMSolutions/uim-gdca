module uim.gdc.bigquery.ports.usecases.queries;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Runs queries and keeps the most recent ones with their results.
interface IQueries {
    QueryJob run(Principal actor, QueryRequest request) @safe;
    JobView[] list(Principal actor) @safe;
    QueryJob get(Principal actor, string id) @safe;
}
