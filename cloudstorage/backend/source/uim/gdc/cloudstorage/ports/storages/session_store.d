module uim.gdc.cloudstorage.ports.storages.session_store;

struct Session {
    /// Digest of the token; the token itself is never stored.
    string id;
    string tenantId;
    string userId;
    long expiresAt;
}

interface ISessionStore {
    void save(Session session) @safe;
    /// Returns false for unknown and expired sessions.
    bool find(string id, long now, out Session session) @safe;
    void remove(string id) @safe;
    /// Removes all sessions of the user except `keepId`.
    void removeForUser(string tenantId, string userId, string keepId = "") @safe;
}
