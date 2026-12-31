module uim.gdc.bigquery.ports.usecases.search;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Central search over everything the caller may read.
interface ISearch {
    SearchHit[] search(Principal actor, string query) @safe;
}
