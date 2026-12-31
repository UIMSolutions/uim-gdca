module uim.gdc.cloudstorage.domain.services.credential_policy;

import std.algorithm.searching : all, canFind;
import std.ascii : isDigit, isLower;
import std.string : strip, toLower;
import std.utf : count;

import uim.gdc.cloudstorage.domain.exceptions.errors;

enum minPasswordLength = 12;
enum maxPasswordLength = 128;

void checkPassword(string password, string username) @safe {
    if (password.length > maxPasswordLength * 4 || password.count > maxPasswordLength) {
        throw new ValidationException("password_too_long", "password must have at most 128 characters");
    }
    if (password.count < minPasswordLength) {
        throw new ValidationException("password_too_short", "password must have at least 12 characters");
    }
    if (username.length > 0 && password.toLower().canFind(username.toLower())) {
        throw new ValidationException("password_contains_username", "password must not contain the user name");
    }
}

string normalizeUsername(string username) @safe {
    auto result = username.strip().toLower();
    if (result.length < 2 || result.length > 64
        || !result.all!(c => c.isLower || c.isDigit || c == '.' || c == '_' || c == '-' || c == '@')) {
        throw new ValidationException("invalid_username",
            "user name must have 2 to 64 characters: a-z, 0-9, '.', '_', '-' or '@'");
    }
    return result;
}

string normalizeTenantName(string name) @safe {
    auto result = name.strip().toLower();
    if (result.length < 2 || result.length > 40 || result[0] == '-' || result[$ - 1] == '-'
        || !result.all!(c => c.isLower || c.isDigit || c == '-')) {
        throw new ValidationException("invalid_tenant_name",
            "tenant name must have 2 to 40 characters: a-z, 0-9 or '-', not starting or ending with '-'");
    }
    return result;
}

/// Trims a free-text value and enforces that it is present and not excessive.
string requireText(string value, string field, size_t maxLength = 200) @safe {
    auto result = value.strip();
    if (result.length == 0) {
        throw new ValidationException("required_field", field ~ " is required");
    }
    return limitText(result, field, maxLength);
}

string limitText(string value, string field, size_t maxLength = 200) @safe {
    auto result = value.strip();
    if (result.length > maxLength) {
        throw new ValidationException("value_too_long", field ~ " is too long");
    }
    return result;
}
