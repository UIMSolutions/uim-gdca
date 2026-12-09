module uim.gdc.observability.apis.api;

import std.array : array;
import std.datetime.systime : Clock;
import std.exception : enforce;
import std.string : strip, toUpper;
import std.uuid : randomUUID;
import vibe.vibe;

import uim.gdc.observability.models.event : ObservabilityEvent, EventStats;
import uim.gdc.observability.models.requests.event : CreateEventRequest;

class ObservabilityStore {
private:
    ObservabilityEvent[string] events;

    static string nowIso8601() @safe {
        return Clock.currTime().toISOExtString();
    }

public:
    ObservabilityEvent createEvent(CreateEventRequest request) @safe {
        enforce(request.source.strip().length > 0, "source is required");
        enforce(request.message.strip().length > 0, "message is required");

        auto severityValue = request.severity.strip().length > 0 ? request.severity.strip().toUpper() : "INFO";

        auto item = ObservabilityEvent(
            randomUUID().toString(),
            request.source.strip(),
            severityValue,
            request.message.strip(),
            request.traceId.strip(),
            nowIso8601()
        );

        events[item.id] = item;
        return item;
    }

    ObservabilityEvent[] listEvents() @safe {
        return events.byValue.array;
    }

    ObservabilityEvent getEvent(string id) @safe {
        enforce(id in events, "event not found");
        return events[id];
    }

    EventStats stats() @safe {
        auto items = listEvents();
        auto lastEventAt = items.length > 0 ? items[$ - 1].createdAt : "";
        return EventStats(cast(ulong)items.length, lastEventAt);
    }
}

interface IObservabilityApi {
    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/events")
    ObservabilityEvent createEvent(CreateEventRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/events")
    ObservabilityEvent[] listEvents() @safe;

    @method(HTTPMethod.GET)
    @path("/v1/events/:id")
    ObservabilityEvent getEvent(string _id) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/stats")
    EventStats stats() @safe;
}

class ObservabilityApi : IObservabilityApi {
private:
    ObservabilityStore store;

public:
    this(ObservabilityStore observabilityStore) @safe {
        store = observabilityStore;
    }

    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe {
        Json payload = Json.emptyObject;
        payload["status"] = "ok";
        payload["service"] = "uim-gdc-observability";
        return payload;
    }

    @method(HTTPMethod.POST)
    @path("/v1/events")
    ObservabilityEvent createEvent(CreateEventRequest request) @safe {
        try {
            return store.createEvent(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/events")
    ObservabilityEvent[] listEvents() @safe {
        return store.listEvents();
    }

    @method(HTTPMethod.GET)
    @path("/v1/events/:id")
    ObservabilityEvent getEvent(string _id) @safe {
        try {
            return store.getEvent(_id);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/stats")
    EventStats stats() @safe {
        return store.stats();
    }
}
