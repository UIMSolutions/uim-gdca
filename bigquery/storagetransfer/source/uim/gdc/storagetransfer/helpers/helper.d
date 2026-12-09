module uim.gdc.storagetransfer.helpers.helper;

import std.conv : to;
import std.process : environment;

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
