module uim.gdc.cloudstorage.application.usecases.profile;

import std.algorithm.searching : canFind;

import uim.gdc.cloudstorage.application.dtos.requests;
import uim.gdc.cloudstorage.application.dtos.views;
import uim.gdc.cloudstorage.application.services.identity_directory;
import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

private immutable supportedLanguages = ["en", "de"];
private immutable supportedThemes = [
    "sap_fiori_3", "sap_fiori_3_dark", "sap_horizon", "sap_horizon_dark", "sap_horizon_hcb", "sap_horizon_hcw"
];

ProfileView profileOf(Principal principal, IdentityDirectory directory) @safe {
    auto user = principal.user;
    auto tenant = principal.tenant;
    return ProfileView(
        UserView.of(user),
        TenantSummary(tenant.id, tenant.name, tenant.displayName),
        directory.roleNamesOf(user),
        principal.permissions,
        SettingsView(user.language, user.theme, user.notificationsEnabled)
    );
}

/// What users can do with their own account. Needs no permission.
class ProfileService {
private:
    IdentityDirectory directory;
    IClock clock;

    ProfileView store(Principal actor, User user) @safe {
        user.updatedAt = clock.nowIso8601();
        directory.users.save(user);
        actor.user = user;
        return profileOf(actor, directory);
    }

public:
    this(IdentityDirectory directory, IClock clock) @safe {
        this.directory = directory;
        this.clock = clock;
    }

    ProfileView get(Principal actor) @safe {
        return profileOf(actor, directory);
    }

    ProfileView updateProfile(Principal actor, UpdateProfileRequest request) @safe {
        auto user = actor.user;
        user.displayName = requireText(request.displayName, "displayName");
        user.email = limitText(request.email, "email");
        return store(actor, user);
    }

    ProfileView updateSettings(Principal actor, UpdateSettingsRequest request) @safe {
        if (!supportedLanguages.canFind(request.language)) {
            throw new ValidationException("invalid_language", "language must be en or de");
        }
        if (!supportedThemes.canFind(request.theme)) {
            throw new ValidationException("invalid_theme", "unknown theme");
        }
        auto user = actor.user;
        user.language = request.language;
        user.theme = request.theme;
        user.notificationsEnabled = request.notificationsEnabled;
        return store(actor, user);
    }
}
