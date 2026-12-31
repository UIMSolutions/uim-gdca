module uim.gdc.cloudstorage.infrastructure.security.pbkdf2_password_hasher;

import std.array : split;
import std.base64 : Base64;
import std.conv : to;

import deimos.openssl.evp : EVP_sha256, PKCS5_PBKDF2_HMAC;
import vibe.core.concurrency : performInWorker;
import vibe.crypto.cryptorand : secureRNG;

import uim.gdc.cloudstorage.ports.services.security;

/**
 * PBKDF2-HMAC-SHA256, stored as `pbkdf2-sha256$<iterations>$<salt>$<key>`.
 *
 * The derivation runs in a worker thread, because it would otherwise block the
 * event loop, and with it every other request, for a noticeable time.
 */
class Pbkdf2PasswordHasher : IPasswordHasher {
private:
    enum scheme = "pbkdf2-sha256";
    enum keyLength = 32;
    uint iterations;

    /// Returns null on failure.
    static immutable(ubyte)[] derive(string password, immutable(ubyte)[] salt, uint iterations) @trusted nothrow {
        auto key = new ubyte[keyLength];
        auto ok = PKCS5_PBKDF2_HMAC(password.ptr, cast(int) password.length, salt.ptr, cast(int) salt.length,
            cast(int) iterations, EVP_sha256(), keyLength, key.ptr);
        return ok == 1 ? cast(immutable) key : null;
    }

    static immutable(ubyte)[] deriveInWorker(string password, immutable(ubyte)[] salt, uint iterations) @safe {
        auto key = performInWorker(&derive, password, salt, iterations);
        if (key.length != keyLength) {
            throw new Exception("password derivation failed");
        }
        return key;
    }

public:
    /// The default follows the OWASP recommendation for PBKDF2-HMAC-SHA256.
    this(uint iterations = 600_000) @safe {
        this.iterations = iterations;
    }

    string hash(string password) @safe {
        ubyte[16] random;
        secureRNG().read(random[]);
        auto salt = random[].idup;
        auto key = deriveInWorker(password, salt, iterations);
        return scheme ~ "$" ~ iterations.to!string ~ "$" ~ Base64.encode(salt).idup ~ "$" ~ Base64.encode(key).idup;
    }

    bool verify(string password, string storedHash) @safe {
        auto parts = storedHash.split("$");
        if (parts.length != 4 || parts[0] != scheme) {
            return false;
        }
        auto expected = Base64.decode(parts[3]);
        auto actual = deriveInWorker(password, Base64.decode(parts[2]).idup, parts[1].to!uint);
        if (expected.length != actual.length) {
            return false;
        }
        // Constant time comparison.
        uint difference;
        foreach (index, value; actual) {
            difference |= value ^ expected[index];
        }
        return difference == 0;
    }
}
