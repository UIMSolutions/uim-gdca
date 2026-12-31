module uim.gdc.bigquery.ports.usecases.authentication;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// Login, session validation, logout and password change.
interface IAuthentication {
    LoginResult login(LoginRequest request, string clientAddress) @safe;
    Principal authenticate(string token) @safe;
    void logout(Principal actor) @safe;
    void changePassword(Principal actor, ChangePasswordRequest request) @safe;
}
