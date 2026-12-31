module uim.gdc.bigquery.domain.exceptions.errors;

/// Base of all business errors. `code` is stable and is what clients translate.
class BigQueryException : Exception {
    string code;

    this(string code, string message) @safe {
        super(message);
        this.code = code;
    }
}

class ValidationException : BigQueryException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class NotFoundException : BigQueryException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class ConflictException : BigQueryException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class UnauthenticatedException : BigQueryException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class ForbiddenException : BigQueryException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class TooManyAttemptsException : BigQueryException {
    this() @safe {
        super("too_many_attempts", "too many failed attempts, try again later");
    }
}

/// A change could not be stored and was undone. The message is for the log, not for users.
class StorageException : BigQueryException {
    this(string message) @safe {
        super("storage_unavailable", message);
    }
}
