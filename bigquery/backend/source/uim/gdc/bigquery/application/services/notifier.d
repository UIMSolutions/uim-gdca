module uim.gdc.bigquery.application.services.notifier;

import std.algorithm.searching : canFind;
import std.algorithm.sorting : sort;

import uim.gdc.bigquery.application.services.identity_directory;
import uim.gdc.bigquery.application.services.removal;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// Creates notifications on behalf of other use cases.
class Notifier {
private:
    enum maxPerUser = 100;

    IRepository!Notification notifications;
    IdentityDirectory directory;
    IClock clock;
    IIdentifierGenerator identifiers;

public:
    this(IRepository!Notification notifications, IdentityDirectory directory, IClock clock,
        IIdentifierGenerator identifiers) @safe {
        this.notifications = notifications;
        this.directory = directory;
        this.clock = clock;
        this.identifiers = identifiers;
    }

    void notify(User recipient, NotificationType type, string subject, string actor) @safe {
        if (!recipient.notificationsEnabled && !type.isSecurityNotification) {
            return;
        }
        auto partition = Notification.partitionFor(recipient.tenantId, recipient.id);
        auto existing = notifications.list(partition);
        if (existing.length >= maxPerUser) {
            existing.sort!((a, b) => a.createdAt < b.createdAt);
            foreach (outdated; existing[0 .. $ - (maxPerUser - 1)]) {
                notifications.removeIfPresent(partition, outdated.id);
            }
        }
        notifications.save(Notification(identifiers.generate(), recipient.tenantId, recipient.id, type, subject,
            actor, false, clock.nowIso8601()));
    }

    /// Notifies all other active users of the tenant who hold the permission.
    void notifyHolders(Principal actor, Permission permission, NotificationType type, string subject) @safe {
        auto roles = directory.roles.list(actor.tenantId);
        foreach (user; directory.users.list(actor.tenantId)) {
            if (user.active && user.id != actor.user.id && effectivePermissions(user, roles).canFind(permission)) {
                notify(user, type, subject, actor.user.displayName);
            }
        }
    }

    void forgetUser(string tenantId, string userId) @safe {
        auto partition = Notification.partitionFor(tenantId, userId);
        foreach (notification; notifications.list(partition)) {
            notifications.removeIfPresent(partition, notification.id);
        }
    }
}
