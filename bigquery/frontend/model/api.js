sap.ui.define([], () => {
    "use strict";

    let sessionLost = () => {};

    class ApiError extends Error {
        constructor(status, code, message) {
            super(message);
            this.status = status;
            this.code = code;
        }
    }

    async function send(method, path, body) {
        const options = {
            method,
            credentials: "same-origin",
            headers: { "X-Requested-With": "XMLHttpRequest", "Accept": "application/json" }
        };
        if (body !== undefined) {
            options.headers["Content-Type"] = "application/json";
            options.body = JSON.stringify(body);
        }

        let response;
        try {
            // Relative, so that the application also works below a path prefix.
            response = await fetch(`v1/${path}`, options);
        } catch {
            throw new ApiError(0, "network_error", "The service cannot be reached");
        }
        const content = await response.json().catch(() => ({}));
        if (!response.ok) {
            if (content.code === "not_authenticated") {
                sessionLost();
            }
            const code = response.status === 413 ? "request_too_large" : content.code;
            throw new ApiError(response.status, code, content.statusMessage || response.statusText);
        }
        return content;
    }

    /** Joins path segments, encoding each one. */
    const path = (...segments) => segments.map(encodeURIComponent).join("/");

    return {
        path,
        get: (resource) => send("GET", resource),
        post: (resource, body = {}) => send("POST", resource, body),
        put: (resource, body) => send("PUT", resource, body),
        remove: (resource) => send("DELETE", resource),
        onSessionLost(callback) {
            sessionLost = callback;
        }
    };
});
