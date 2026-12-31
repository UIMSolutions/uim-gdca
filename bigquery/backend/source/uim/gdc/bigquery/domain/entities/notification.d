module uim.gdc.bigquery.domain.entities.notification;

/// Language-neutral notification: clients translate `type` and fill in `subject` and `actor`.
struct Notification {
    string id;
    string tenantId;
    string userId;
    string type;
    string subject;
    string actor;
    bool read;
    string createdAt;

    static string partitionFor(string tenantId, string userId) @safe pure nothrow {
        return tenantId ~ "." ~ userId;
    }

    string partition() const @safe pure nothrow {
        return partitionFor(tenantId, userId);
    }
}

enum NotificationType : string {
    datasetCreated = "datasetCreated",
    datasetDeleted = "datasetDeleted",
    tableDeleted = "tableDeleted",
    userCreated = "userCreated",
    tenantCreated = "tenantCreated",
    rolesChanged = "rolesChanged",
    passwordChanged = "passwordChanged",
    passwordReset = "passwordReset"
}

/// Security notifications are delivered even if the user switched off activity notifications.
bool isSecurityNotification(NotificationType type) @safe pure nothrow {
    return type == NotificationType.rolesChanged
        || type == NotificationType.passwordChanged
        || type == NotificationType.passwordReset;
}
