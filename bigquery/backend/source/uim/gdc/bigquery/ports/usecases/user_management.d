module uim.gdc.bigquery.ports.usecases.user_management;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Users of the tenant of the caller.
interface IUserManagement {
    UserView[] list(Principal actor) @safe;
    UserView create(Principal actor, CreateUserRequest request) @safe;
    UserView update(Principal actor, string id, UpdateUserRequest request) @safe;
    void resetPassword(Principal actor, string id, ResetPasswordRequest request) @safe;
    void remove(Principal actor, string id) @safe;
}
