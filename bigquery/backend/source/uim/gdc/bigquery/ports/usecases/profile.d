module uim.gdc.bigquery.ports.usecases.profile;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// What users can do with their own account.
interface IProfile {
    ProfileView get(Principal actor) @safe;
    ProfileView updateProfile(Principal actor, UpdateProfileRequest request) @safe;
    ProfileView updateSettings(Principal actor, UpdateSettingsRequest request) @safe;
}
