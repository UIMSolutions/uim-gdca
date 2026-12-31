module uim.gdc.cloudstorage.ports.services.security;

/// Implementations may suspend the calling fiber; re-read state after calling.
interface IPasswordHasher {
    string hash(string password) @safe;
    bool verify(string password, string storedHash) @safe;
}

interface ITokenService {
    /// Cryptographically random, unguessable token.
    string createToken() @safe;
    /// One-way digest under which a token is stored.
    string digest(string token) @safe;
}
