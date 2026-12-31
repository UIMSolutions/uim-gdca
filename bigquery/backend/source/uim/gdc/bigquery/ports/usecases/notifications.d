module uim.gdc.bigquery.ports.usecases.notifications;

import uim.gdc.bigquery.application.dtos.requests;
import uim.gdc.bigquery.application.dtos.views;
import uim.gdc.bigquery.domain;

/// The notifications of the caller.
interface INotifications {
    NotificationList list(Principal actor) @safe;
    void markRead(Principal actor, string id) @safe;
    void markAllRead(Principal actor) @safe;
    void remove(Principal actor, string id) @safe;
}
