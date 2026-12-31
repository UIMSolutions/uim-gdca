module uim.gdc.cloudstorage.application.usecases.authentication;

import std.string : strip, toLower;

import uim.gdc.cloudstorage.application.dtos.requests;
import uim.gdc.cloudstorage.application.dtos.views;
import uim.gdc.cloudstorage.application.services.identity_directory;
import uim.gdc.cloudstorage.application.services.login_throttle;
import uim.gdc.cloudstorage.application.services.notifier;
import uim.gdc.cloudstorage.application.usecases.profile;
import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

/// Login, session validation, logout and password change.
class AuthenticationService {
private:
    IdentityDirectory directory;
    ISessionStore sessions;
    IPasswordHasher hasher;
    ITokenService tokens;
    LoginThrottle throttle;
    Notifier notifier;
    IClock clock;
    long sessionSeconds;
    /// Verified for unknown users, so that response times do not reveal which accounts exist.
    string decoyHash;

    static UnauthenticatedException invalidCredentials() @safe {
        return new UnauthenticatedException("invalid_credentials", "tenant, user name or password is wrong");
    }

public:
    this(IdentityDirectory directory, ISessionStore sessions, IPasswordHasher hasher, ITokenService tokens,
        Notifier notifier, IClock clock, long sessionSeconds) @safe {
        this.directory = directory;
        this.sessions = sessions;
        this.hasher = hasher;
        this.tokens = tokens;
        this.notifier = notifier;
        this.clock = clock;
        this.sessionSeconds = sessionSeconds;
        throttle = new LoginThrottle(clock);
        decoyHash = hasher.hash(tokens.createToken());
    }

    LoginResult login(LoginRequest request, string clientAddress) @safe {
        auto tenantName = request.tenant.strip().toLower();
        auto username = request.username.strip().toLower();
        if (tenantName.length > 64 || username.length > 64 || request.password.length > maxPasswordLength * 4) {
            throw invalidCredentials();
        }

        auto throttleKey = "login|" ~ tenantName ~ "|" ~ username ~ "|" ~ clientAddress;
        throttle.begin(throttleKey);

        Tenant tenant;
        User user;
        auto known = directory.findTenantByName(tenantName, tenant)
            && directory.findUserByName(tenant.id, username, user);
        auto matches = hasher.verify(request.password, known ? user.passwordHash : decoyHash);
        if (!known || !matches) {
            throw invalidCredentials();
        }

        // Verification suspends this fiber: the account may have changed in the meantime.
        auto verifiedHash = user.passwordHash;
        tenant = directory.tenants.get(Tenant.allTenants, tenant.id);
        if (!directory.findUserByName(tenant.id, username, user) || user.passwordHash != verifiedHash) {
            throw invalidCredentials();
        }
        if (!tenant.active) {
            throw new ForbiddenException("tenant_suspended", "this tenant is suspended");
        }
        if (!user.active) {
            throw new ForbiddenException("user_inactive", "this user is deactivated");
        }
        throttle.succeeded(throttleKey);

        user.lastLoginAt = clock.nowIso8601();
        directory.users.save(user);

        auto token = tokens.createToken();
        auto session = Session(tokens.digest(token), tenant.id, user.id, clock.nowUnix() + sessionSeconds);
        sessions.save(session);
        auto principal = Principal(user, tenant, directory.permissionsOf(user), session.id);
        return LoginResult(token, session.expiresAt, profileOf(principal, directory));
    }

    /// Resolves a token. User, tenant and permissions are read afresh, so changes apply at once.
    Principal authenticate(string token) @safe {
        Session session;
        if (token.length > 0 && sessions.find(tokens.digest(token), clock.nowUnix(), session)) {
            try {
                auto tenant = directory.tenants.get(Tenant.allTenants, session.tenantId);
                auto user = directory.users.get(session.tenantId, session.userId);
                if (tenant.active && user.active) {
                    return Principal(user, tenant, directory.permissionsOf(user), session.id);
                }
            } catch (NotFoundException) {
                // Deleted account: same as no session.
            }
            sessions.remove(session.id);
        }
        throw new UnauthenticatedException("not_authenticated", "please sign in");
    }

    void logout(Principal actor) @safe {
        sessions.remove(actor.sessionId);
    }

    /// Keeps the current session and ends all others of the user.
    void changePassword(Principal actor, ChangePasswordRequest request) @safe {
        checkPassword(request.newPassword, actor.user.username);
        if (request.newPassword == request.currentPassword) {
            throw new ValidationException("password_unchanged", "the new password must differ from the current one");
        }

        auto throttleKey = "change|" ~ actor.tenantId ~ "|" ~ actor.user.id;
        throttle.begin(throttleKey);
        if (!hasher.verify(request.currentPassword, actor.user.passwordHash)) {
            throw new ValidationException("wrong_password", "the current password is wrong");
        }
        throttle.succeeded(throttleKey);
        auto newHash = hasher.hash(request.newPassword);

        auto user = directory.users.get(actor.tenantId, actor.user.id);
        if (user.passwordHash != actor.user.passwordHash) {
            throw new ConflictException("concurrent_change", "the password was changed in the meantime");
        }
        user.passwordHash = newHash;
        user.mustChangePassword = false;
        user.updatedAt = clock.nowIso8601();
        directory.users.save(user);
        sessions.removeForUser(user.tenantId, user.id, actor.sessionId);
        notifier.notify(user, NotificationType.passwordChanged, user.username, user.displayName);
    }
}
