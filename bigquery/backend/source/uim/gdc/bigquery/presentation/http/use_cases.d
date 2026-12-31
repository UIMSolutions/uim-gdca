module uim.gdc.bigquery.presentation.http.use_cases;

import uim.gdc.bigquery.ports;

/// The driving ports that the web pages and the JSON API call.
struct UseCases {
    IAuthentication authentication;
    IProfile profile;
    ICatalog catalog;
    IQueries queries;
    IUserManagement users;
    IRoleManagement roles;
    ITenantManagement tenants;
    INotifications notifications;
    ISearch search;
}
