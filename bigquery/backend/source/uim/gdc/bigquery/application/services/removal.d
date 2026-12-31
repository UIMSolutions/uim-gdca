module uim.gdc.bigquery.application.services.removal;

import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// For cleaning up: each removal may suspend the fiber, and another request may clean up the same entities.
void removeIfPresent(T)(IRepository!T repository, string partition, string id) @safe {
    try {
        repository.remove(partition, id);
    } catch (NotFoundException) {
        // Somebody else was faster.
    }
}
