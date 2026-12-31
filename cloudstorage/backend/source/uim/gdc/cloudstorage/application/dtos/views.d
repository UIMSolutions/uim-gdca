module uim.gdc.cloudstorage.application.dtos.views;

import uim.gdc.cloudstorage.domain;

/// User as shown to clients: everything except the password hash.
struct UserView {
    string id;
    string username;
    string displayName;
    string email;
    string[] roleIds;
    bool active;
    bool mustChangePassword;
    string lastLoginAt;
    string createdAt;
    string updatedAt;

    static UserView of(User user) @safe {
        return UserView(user.id, user.username, user.displayName, user.email, user.roleIds, user.active,
            user.mustChangePassword, user.lastLoginAt, user.createdAt, user.updatedAt);
    }
}

/// Object without its payload, for listings.
struct ObjectView {
    string id;
    string bucketId;
    string name;
    string contentType;
    string etag;
    ulong size;
    string createdAt;
    string updatedAt;

    static ObjectView of(StorageObject object) @safe {
        return ObjectView(object.id, object.bucketId, object.name, object.contentType, object.etag, object.size,
            object.createdAt, object.updatedAt);
    }
}

struct TenantSummary {
    string id;
    string name;
    string displayName;
}

struct SettingsView {
    string language;
    string theme;
    bool notificationsEnabled;
}

/// Everything the user interface needs to know about the signed-in user.
struct ProfileView {
    UserView user;
    TenantSummary tenant;
    string[] roles;
    string[] permissions;
    SettingsView settings;
}

struct LoginResult {
    string token;
    long expiresAt;
    ProfileView profile;
}

struct NotificationList {
    Notification[] items;
    size_t unread;
}

struct SearchHit {
    /// bucket, object, user, role or tenant
    string type;
    string id;
    string title;
    string subtitle;
    /// Containing bucket, for objects only.
    string bucketId;
}
