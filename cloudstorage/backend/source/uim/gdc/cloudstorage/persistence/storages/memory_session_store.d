module uim.gdc.cloudstorage.persistence.storages.memory_session_store;

import std.array : array;

import uim.gdc.cloudstorage.ports.storages.session_store;

/// Sessions live in this process only: a restart signs everybody out.
class MemorySessionStore : ISessionStore {
private:
    Session[string] sessions;
    long lastPurge;

    void purge(long now) @safe {
        foreach (session; sessions.byValue.array) {
            if (session.expiresAt <= now) {
                sessions.remove(session.id);
            }
        }
    }

public:
    void save(Session session) @safe {
        sessions[session.id] = session;
    }

    bool find(string id, long now, out Session session) @safe {
        if (now - lastPurge > 60) {
            purge(now);
            lastPurge = now;
        }
        if (auto found = id in sessions) {
            if (found.expiresAt > now) {
                session = *found;
                return true;
            }
        }
        return false;
    }

    void remove(string id) @safe {
        sessions.remove(id);
    }

    void removeForUser(string tenantId, string userId, string keepId = "") @safe {
        foreach (session; sessions.byValue.array) {
            if (session.tenantId == tenantId && session.userId == userId && session.id != keepId) {
                sessions.remove(session.id);
            }
        }
    }
}
