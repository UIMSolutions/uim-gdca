module uim.gdc.cloudstorage.domain.exceptions.errors;

/// Base of all business errors. `code` is stable and is what clients translate.
class CloudStorageException : Exception {
    string code;

    this(string code, string message) @safe {
        super(message);
        this.code = code;
    }
}

class ValidationException : CloudStorageException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class NotFoundException : CloudStorageException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class ConflictException : CloudStorageException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class UnauthenticatedException : CloudStorageException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class ForbiddenException : CloudStorageException {
    this(string code, string message) @safe {
        super(code, message);
    }
}

class TooManyAttemptsException : CloudStorageException {
    this() @safe {
        super("too_many_attempts", "too many failed attempts, try again later");
    }
}
