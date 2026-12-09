module uim.gdc.observability.models.requests.event;

struct CreateEventRequest {
    string source;
    string severity;
    string message;
    string traceId;
}
