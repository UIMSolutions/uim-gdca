module uim.gdc.bigquery.application.usecases.notifications;

import std.algorithm.searching : count;
import std.algorithm.sorting : sort;

import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;
import uim.gdc.bigquery.ports;

/// The caller's own notifications. Needs no permission.
class NotificationService : INotifications {
private:
    IRepository!Notification notifications;

    static string partitionOf(Principal actor) @safe {
        return Notification.partitionFor(actor.tenantId, actor.user.id);
    }

public:
    this(IRepository!Notification notifications) @safe {
        this.notifications = notifications;
    }

    NotificationList list(Principal actor) @safe {
        auto items = notifications.list(partitionOf(actor));
        items.sort!((a, b) => a.createdAt > b.createdAt);
        return NotificationList(items, items.count!(item => !item.read));
    }

    void markRead(Principal actor, string id) @safe {
        auto notification = notifications.get(partitionOf(actor), id);
        if (!notification.read) {
            notification.read = true;
            notifications.save(notification);
        }
    }

    void markAllRead(Principal actor) @safe {
        foreach (notification; notifications.list(partitionOf(actor))) {
            try {
                markRead(actor, notification.id);
            } catch (NotFoundException) {
                // Removed while the ones before were being stored.
            }
        }
    }

    void remove(Principal actor, string id) @safe {
        notifications.remove(partitionOf(actor), id);
    }
}
