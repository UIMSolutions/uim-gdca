module uim.gdc.bigquery.presentation.http.errors;

import uim.gdc.bigquery.domain;

int statusOf(const BigQueryException error) @safe {
    if (cast(const ValidationException) error) return 400;
    if (cast(const UnauthenticatedException) error) return 401;
    if (cast(const ForbiddenException) error) return 403;
    if (cast(const NotFoundException) error) return 404;
    if (cast(const ConflictException) error) return 409;
    if (cast(const TooManyAttemptsException) error) return 429;
    if (cast(const StorageException) error) return 503;
    return 500;
}
