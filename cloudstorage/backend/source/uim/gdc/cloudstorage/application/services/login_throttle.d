module uim.gdc.cloudstorage.application.services.login_throttle;

import std.array : array;

import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

/// Limits password guessing: after `maxAttempts` failures a key is blocked until the window ends.
class LoginThrottle {
private:
    enum maxAttempts = 5;
    enum windowSeconds = 300;
    enum purgeThreshold = 1000;

    struct Window {
        uint attempts;
        long endsAt;
    }

    Window[string] windows;
    IClock clock;

    void purge(long now) @safe {
        foreach (key; windows.byKey.array) {
            if (windows[key].endsAt <= now) {
                windows.remove(key);
            }
        }
    }

public:
    this(IClock clock) @safe {
        this.clock = clock;
    }

    /// Counts the attempt before it is verified, so that parallel attempts cannot exceed the limit.
    void begin(string key) @safe {
        auto now = clock.nowUnix();
        if (windows.length > purgeThreshold) {
            purge(now);
        }
        auto window = windows.get(key, Window.init);
        if (window.endsAt <= now) {
            window = Window(0, now + windowSeconds);
        }
        if (window.attempts >= maxAttempts) {
            throw new TooManyAttemptsException();
        }
        window.attempts++;
        windows[key] = window;
    }

    void succeeded(string key) @safe {
        windows.remove(key);
    }
}
