module uim.gdc.bigquery.application.dtos.views;

import uim.gdc.bigquery.domain;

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

/// Query job without its result, for listings.
struct JobView {
    string id;
    string sql;
    bool useLegacySql;
    uint maxResults;
    string state;
    ulong totalBytesProcessed;
    ulong totalRows;
    string createdBy;
    string createdAt;
    string updatedAt;

    static JobView of(QueryJob job) @safe {
        return JobView(job.id, job.sql, job.useLegacySql, job.maxResults, job.state, job.totalBytesProcessed,
            job.totalRows, job.createdBy, job.createdAt, job.updatedAt);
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
    /// dataset, table, job, user, role or tenant
    string type;
    string id;
    string title;
    string subtitle;
    /// Containing dataset, for tables only.
    string datasetId;
}
