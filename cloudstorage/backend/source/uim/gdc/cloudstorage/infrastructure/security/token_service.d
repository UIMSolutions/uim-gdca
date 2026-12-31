module uim.gdc.cloudstorage.infrastructure.security.token_service;

import std.digest : LetterCase, toHexString;
import std.digest.sha : sha256Of;

import vibe.crypto.cryptorand : secureRNG;

import uim.gdc.cloudstorage.ports.services.security;

class SecureTokenService : ITokenService {
    string createToken() @safe {
        ubyte[32] bytes;
        secureRNG().read(bytes[]);
        return toHexString!(LetterCase.lower)(bytes).idup;
    }

    string digest(string token) @safe {
        return toHexString!(LetterCase.lower)(sha256Of(token)).idup;
    }
}
