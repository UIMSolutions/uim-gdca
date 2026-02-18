module app;

import std.array : array;
import std.conv : to;
import std.datetime.systime : Clock;
import std.exception : enforce;
import std.process : environment;
import std.uuid : randomUUID;
import vibe.vibe;

enum SeverityLevel {
    LOW,
    MEDIUM,
    HIGH,
    CRITICAL
}

struct CreateEventRequest {
    string source;
    string ruleId;
    string severity = "MEDIUM";
    string description;
    string sourceIp;
    string destination;
    string context;
}

struct AcknowledgeEventRequest {
    string analyst;
    string note;
}

struct SecurityEvent {
    string id;
    string source;
    string ruleId;
    string severity;
    string status;
    string description;
    string sourceIp;
    string destination;
    string context;
    string analyst;
    string note;
    string createdAt;
    string updatedAt;
}

struct CreatePolicyRequest {
    string name;
    string matchRuleId;
    string minSeverity = "MEDIUM";
    string action = "BLOCK";
    bool enabled = true;
    string response;
}

struct Policy {
    string id;
    string name;
    string matchRuleId;
    string minSeverity;
    string action;
    bool enabled;
    string response;
    string createdAt;
    string updatedAt;
}

struct PreventRequest {
    string eventId;
}

struct PreventDecision {
    string eventId;
    bool prevented;
    string action;
    string policyId;
    string policyName;
    string reason;
    string evaluatedAt;
}

class IdpsStore {
private:
    SecurityEvent[string] events;
    Policy[string] policies;

    static string nowIso8601() @safe {
        return Clock.currTime().toISOExtString();
    }

    static SeverityLevel parseSeverity(string level) @safe {
        switch (level.toUpper()) {
            case "LOW": return SeverityLevel.LOW;
            case "MEDIUM": return SeverityLevel.MEDIUM;
            case "HIGH": return SeverityLevel.HIGH;
            case "CRITICAL": return SeverityLevel.CRITICAL;
            default: throw new Exception("invalid severity, expected LOW|MEDIUM|HIGH|CRITICAL");
        }
    }

    static bool severityMeets(string eventSeverity, string minimumSeverity) @safe {
        return parseSeverity(eventSeverity) >= parseSeverity(minimumSeverity);
    }

public:
    SecurityEvent createEvent(CreateEventRequest request) @safe {
        enforce(request.source.length > 0, "source is required");
        enforce(request.ruleId.length > 0, "ruleId is required");
        enforce(request.description.length > 0, "description is required");

        auto severity = request.severity.length > 0 ? request.severity.toUpper() : "MEDIUM";
        parseSeverity(severity);

        auto item = SecurityEvent(
            randomUUID().toString(),
            request.source,
            request.ruleId,
            severity,
            "OPEN",
            request.description,
            request.sourceIp,
            request.destination,
            request.context,
            "",
            "",
            nowIso8601(),
            nowIso8601()
        );

        events[item.id] = item;
        return item;
    }

    SecurityEvent[] listEvents() @safe {
        return events.byValue.array;
    }

    SecurityEvent getEvent(string id) @safe {
        enforce(id in events, "event not found");
        return events[id];
    }

    SecurityEvent acknowledgeEvent(string id, AcknowledgeEventRequest request) @safe {
        enforce(id in events, "event not found");
        enforce(request.analyst.length > 0, "analyst is required");

        auto item = events[id];
        item.status = "ACKNOWLEDGED";
        item.analyst = request.analyst;
        item.note = request.note;
        item.updatedAt = nowIso8601();
        events[id] = item;
        return item;
    }

    Policy createPolicy(CreatePolicyRequest request) @safe {
        enforce(request.name.length > 0, "name is required");
        enforce(request.matchRuleId.length > 0, "matchRuleId is required");
        enforce(request.action.length > 0, "action is required");

        auto minSeverity = request.minSeverity.length > 0 ? request.minSeverity.toUpper() : "MEDIUM";
        parseSeverity(minSeverity);

        auto item = Policy(
            randomUUID().toString(),
            request.name,
            request.matchRuleId,
            minSeverity,
            request.action.toUpper(),
            request.enabled,
            request.response,
            nowIso8601(),
            nowIso8601()
        );

        policies[item.id] = item;
        return item;
    }

    Policy[] listPolicies() @safe {
        return policies.byValue.array;
    }

    Policy setPolicyState(string id, bool enabled) @safe {
        enforce(id in policies, "policy not found");

        auto item = policies[id];
        item.enabled = enabled;
        item.updatedAt = nowIso8601();
        policies[id] = item;

        return item;
    }

    PreventDecision prevent(PreventRequest request) @safe {
        enforce(request.eventId.length > 0, "eventId is required");
        enforce(request.eventId in events, "event not found");

        auto item = events[request.eventId];

        foreach (policy; policies.byValue) {
            if (!policy.enabled) {
                continue;
            }

            if (policy.matchRuleId != item.ruleId) {
                continue;
            }

            if (!severityMeets(item.severity, policy.minSeverity)) {
                continue;
            }

            return PreventDecision(
                item.id,
                true,
                policy.action,
                policy.id,
                policy.name,
                "matched active policy",
                nowIso8601()
            );
        }

        return PreventDecision(
            item.id,
            false,
            "ALLOW",
            "",
            "",
            "no active policy matched",
            nowIso8601()
        );
    }
}

interface IIdpsApi {
    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/events")
    SecurityEvent createEvent(CreateEventRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/events")
    SecurityEvent[] listEvents() @safe;

    @method(HTTPMethod.GET)
    @path("/v1/events/:id")
    SecurityEvent getEvent(string _id) @safe;

    @method(HTTPMethod.POST)
    @path("/v1/events/:id/ack")
    SecurityEvent acknowledgeEvent(string _id, AcknowledgeEventRequest request) @safe;

    @method(HTTPMethod.POST)
    @path("/v1/policies")
    Policy createPolicy(CreatePolicyRequest request) @safe;

    @method(HTTPMethod.GET)
    @path("/v1/policies")
    Policy[] listPolicies() @safe;

    @method(HTTPMethod.POST)
    @path("/v1/policies/:id/enable")
    Policy enablePolicy(string _id) @safe;

    @method(HTTPMethod.POST)
    @path("/v1/policies/:id/disable")
    Policy disablePolicy(string _id) @safe;

    @method(HTTPMethod.POST)
    @path("/v1/prevent")
    PreventDecision evaluateAndPrevent(PreventRequest request) @safe;
}

class IdpsApi : IIdpsApi {
private:
    IdpsStore store;

public:
    this(IdpsStore idpsStore) @safe {
        store = idpsStore;
    }

    @method(HTTPMethod.GET)
    @path("/healthz")
    Json healthz() @safe {
        Json payload;
        payload["status"] = "ok";
        payload["service"] = "gdc-idps-service";
        return payload;
    }

    @method(HTTPMethod.POST)
    @path("/v1/events")
    SecurityEvent createEvent(CreateEventRequest request) @safe {
        try {
            return store.createEvent(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/events")
    SecurityEvent[] listEvents() @safe {
        return store.listEvents();
    }

    @method(HTTPMethod.GET)
    @path("/v1/events/:id")
    SecurityEvent getEvent(string _id) @safe {
        try {
            return store.getEvent(_id);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.POST)
    @path("/v1/events/:id/ack")
    SecurityEvent acknowledgeEvent(string _id, AcknowledgeEventRequest request) @safe {
        try {
            return store.acknowledgeEvent(_id, request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.POST)
    @path("/v1/policies")
    Policy createPolicy(CreatePolicyRequest request) @safe {
        try {
            return store.createPolicy(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }

    @method(HTTPMethod.GET)
    @path("/v1/policies")
    Policy[] listPolicies() @safe {
        return store.listPolicies();
    }

    @method(HTTPMethod.POST)
    @path("/v1/policies/:id/enable")
    Policy enablePolicy(string _id) @safe {
        try {
            return store.setPolicyState(_id, true);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.POST)
    @path("/v1/policies/:id/disable")
    Policy disablePolicy(string _id) @safe {
        try {
            return store.setPolicyState(_id, false);
        } catch (Exception e) {
            throw new HTTPStatusException(404, e.msg);
        }
    }

    @method(HTTPMethod.POST)
    @path("/v1/prevent")
    PreventDecision evaluateAndPrevent(PreventRequest request) @safe {
        try {
            return store.prevent(request);
        } catch (Exception e) {
            throw new HTTPStatusException(400, e.msg);
        }
    }
}

string envOrDefault(string key, string fallback) {
    auto value = environment.get(key, fallback);
    return value.length == 0 ? fallback : value;
}

ushort envPort() {
    try {
        return to!ushort(envOrDefault("PORT", "8080"));
    } catch (Exception) {
        return 8080;
    }
}

void main() {
    auto settings = new HTTPServerSettings;
    settings.port = envPort();
    settings.bindAddresses = [envOrDefault("BIND", "0.0.0.0")];

    auto router = new URLRouter;
    router.registerRestInterface(new IdpsApi(new IdpsStore));

    listenHTTP(settings, router);
    logInfo("gdc-idps-service listening on %s:%s", settings.bindAddresses[0], settings.port);
    runApplication();
}
