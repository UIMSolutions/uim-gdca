module uim.gdc.cloudstorage.infrastructure.system.system;

import std.datetime.systime : Clock;
import std.datetime.timezone : UTC;
import std.format : format;
import std.uuid : randomUUID;

import uim.gdc.cloudstorage.ports.services.system;

class SystemClock : IClock {
    string nowIso8601() @safe {
        auto now = Clock.currTime(UTC());
        return format!"%04d-%02d-%02dT%02d:%02d:%02d.%03dZ"(now.year, now.month, now.day,
            now.hour, now.minute, now.second, now.fracSecs.total!"msecs");
    }

    long nowUnix() @safe {
        return Clock.currTime(UTC()).toUnixTime();
    }
}

class UUIDIdentifierGenerator : IIdentifierGenerator {
    string generate() @safe {
        return randomUUID().toString();
    }
}
