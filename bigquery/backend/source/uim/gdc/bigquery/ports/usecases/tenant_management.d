module uim.gdc.bigquery.ports.usecases.tenant_management;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Provisions and suspends tenants. Reserved for the system tenant.
interface ITenantManagement {
    Tenant[] list(Principal actor) @safe;
    Tenant create(Principal actor, CreateTenantRequest request) @safe;
    Tenant update(Principal actor, string id, UpdateTenantRequest request) @safe;
}
