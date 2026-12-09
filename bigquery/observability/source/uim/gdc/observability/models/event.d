module uim.gdc.observability.models.event;

struct ObservabilityEvent {
    string id;
    string source;
    string severity;
    string message;
    string traceId;
    string createdAt;
}

struct EventStats {
    ulong eventCount;
    string lastEventAt;
}
