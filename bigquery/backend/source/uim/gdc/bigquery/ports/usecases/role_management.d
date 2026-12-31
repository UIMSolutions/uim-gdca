module uim.gdc.bigquery.ports.usecases.role_management;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Roles and their permissions.
interface IRoleManagement {
    Role[] list(Principal actor) @safe;
    string[] listPermissions(Principal actor) @safe;
    Role create(Principal actor, RoleRequest request) @safe;
    Role update(Principal actor, string id, RoleRequest request) @safe;
    void remove(Principal actor, string id) @safe;
}
