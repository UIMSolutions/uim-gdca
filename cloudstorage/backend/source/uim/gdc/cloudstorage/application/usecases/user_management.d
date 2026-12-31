module uim.gdc.cloudstorage.application.usecases.user_management;

import std.algorithm.comparison : equal;
import std.algorithm.iteration : filter, map, uniq;
import std.algorithm.sorting : sort;
import std.array : array;

import uim.gdc.cloudstorage.application.dtos.requests;
import uim.gdc.cloudstorage.application.dtos.views;
import uim.gdc.cloudstorage.application.services.identity_directory;
import uim.gdc.cloudstorage.application.services.notifier;
import uim.gdc.cloudstorage.domain;
import uim.gdc.cloudstorage.ports;

class UserManagementService {
private:
    IdentityDirectory directory;
    ISessionStore sessions;
    IPasswordHasher hasher;
    Notifier notifier;
    IClock clock;
    IIdentifierGenerator identifiers;

    /// Validates role ids and removes duplicates.
    string[] checkRoles(Principal actor, string[] roleIds) @safe {
        auto result = roleIds.dup.sort.uniq.array;
        foreach (roleId; result) {
            directory.roles.get(actor.tenantId, roleId);
        }
        return result;
    }

    void requireControlOver(Principal actor, User user) @safe {
        directory.requireControlOver(actor, directory.permissionsOf(user));
    }

    void requireUniqueName(string tenantId, string username) @safe {
        User existing;
        if (directory.findUserByName(tenantId, username, existing)) {
            throw new ConflictException("user_exists", "user already exists");
        }
    }

public:
    this(IdentityDirectory directory, ISessionStore sessions, IPasswordHasher hasher, Notifier notifier,
        IClock clock, IIdentifierGenerator identifiers) @safe {
        this.directory = directory;
        this.sessions = sessions;
        this.hasher = hasher;
        this.notifier = notifier;
        this.clock = clock;
        this.identifiers = identifiers;
    }

    UserView[] list(Principal actor) @safe {
        actor.require(Permission.userRead);
        auto users = directory.users.list(actor.tenantId);
        users.sort!((a, b) => a.username < b.username);
        return users.map!(user => UserView.of(user)).array;
    }

    UserView create(Principal actor, CreateUserRequest request) @safe {
        actor.require(Permission.userManage);
        User user;
        user.tenantId = actor.tenantId;
        user.username = normalizeUsername(request.username);
        user.displayName = requireText(request.displayName, "displayName");
        user.email = limitText(request.email, "email");
        user.language = actor.user.language;
        user.mustChangePassword = true;
        checkPassword(request.password, user.username);
        requireUniqueName(actor.tenantId, user.username);

        user.passwordHash = hasher.hash(request.password);

        // Hashing suspends this fiber, so everything that depends on shared state comes after it.
        requireUniqueName(actor.tenantId, user.username);
        user.roleIds = checkRoles(actor, request.roleIds);
        requireControlOver(actor, user);
        user.id = identifiers.generate();
        user.createdAt = user.updatedAt = clock.nowIso8601();
        directory.users.save(user);
        notifier.notifyHolders(actor, Permission.userManage, NotificationType.userCreated, user.username);
        return UserView.of(user);
    }

    UserView update(Principal actor, string id, UpdateUserRequest request) @safe {
        actor.require(Permission.userManage);
        auto user = directory.users.get(actor.tenantId, id);
        requireControlOver(actor, user);
        if (id == actor.user.id && !request.active) {
            throw new ConflictException("own_account", "you cannot deactivate or delete your own account");
        }

        auto previousRoles = user.roleIds;
        user.displayName = requireText(request.displayName, "displayName");
        user.email = limitText(request.email, "email");
        user.roleIds = checkRoles(actor, request.roleIds);
        user.active = request.active;
        user.updatedAt = clock.nowIso8601();
        requireControlOver(actor, user);

        auto others = directory.users.list(actor.tenantId).filter!(other => other.id != id).array;
        directory.requireAdministrator(others ~ user, directory.roles.list(actor.tenantId));

        directory.users.save(user);
        if (!user.active) {
            sessions.removeForUser(user.tenantId, user.id);
        }
        if (!previousRoles.dup.sort.equal(user.roleIds)) {
            notifier.notify(user, NotificationType.rolesChanged, user.username, actor.user.displayName);
        }
        return UserView.of(user);
    }

    /// Sets a temporary password which the user has to replace at the next login.
    void resetPassword(Principal actor, string id, ResetPasswordRequest request) @safe {
        actor.require(Permission.userManage);
        if (id == actor.user.id) {
            throw new ConflictException("use_password_change", "use the password change for your own account");
        }
        auto user = directory.users.get(actor.tenantId, id);
        requireControlOver(actor, user);
        checkPassword(request.password, user.username);

        auto newHash = hasher.hash(request.password);

        user = directory.users.get(actor.tenantId, id);
        requireControlOver(actor, user);
        user.passwordHash = newHash;
        user.mustChangePassword = true;
        user.updatedAt = clock.nowIso8601();
        directory.users.save(user);
        sessions.removeForUser(user.tenantId, user.id);
        notifier.notify(user, NotificationType.passwordReset, user.username, actor.user.displayName);
    }

    void remove(Principal actor, string id) @safe {
        actor.require(Permission.userManage);
        if (id == actor.user.id) {
            throw new ConflictException("own_account", "you cannot deactivate or delete your own account");
        }
        auto user = directory.users.get(actor.tenantId, id);
        requireControlOver(actor, user);
        auto others = directory.users.list(actor.tenantId).filter!(other => other.id != id).array;
        directory.requireAdministrator(others, directory.roles.list(actor.tenantId));

        directory.users.remove(actor.tenantId, id);
        sessions.removeForUser(user.tenantId, user.id);
        notifier.forgetUser(user.tenantId, user.id);
    }
}
