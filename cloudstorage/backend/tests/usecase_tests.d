module usecase_tests;

import std.algorithm.iteration : map;
import std.algorithm.searching : canFind;
import std.array : array;
import std.conv : to;

import fixture;
import uim.gdc.cloudstorage;

@safe:

// Tenants cannot see or touch each other's data, not even with known ids.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto globex = app.addTenant("globex");
    auto bucket = app.storage.createBucket(acme, CreateBucketRequest("logs"));
    auto object = app.storage.uploadObject(acme, bucket.id, UploadObjectRequest("a.txt", "text/plain", "hi"));

    assert(app.storage.listBuckets(globex).length == 0);
    assertFails("not_found", { app.storage.listObjects(globex, bucket.id); });
    assertFails("not_found", { app.storage.getObject(globex, bucket.id, object.id); });
    assertFails("not_found", { app.storage.deleteObject(globex, bucket.id, object.id); });
    assertFails("not_found", { app.storage.uploadObject(globex, bucket.id, UploadObjectRequest("b")); });
    assert(app.search.search(globex, "logs").length == 0);
    assert(app.search.search(app.root, "a.txt").length == 0);
    assertFails("not_found", { app.users.remove(globex, acme.user.id); });
    assertFails("not_found", {
        app.users.create(globex, CreateUserRequest("eve", "Eve", "", strongPassword, acme.user.roleIds));
    });
    // The same bucket name is free in another tenant.
    app.storage.createBucket(globex, CreateBucketRequest("LOGS"));
    assertFails("bucket_exists", { app.storage.createBucket(acme, CreateBucketRequest("LOGS")); });
}

// Only the system tenant manages tenants, and the permission cannot be granted elsewhere.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    assertFails("forbidden", { app.tenants.list(acme); });
    assertFails("unknown_permission", {
        app.roles.create(acme, RoleRequest("super", "", [Permission.tenantManage]));
    });
    assertFails("tenant_exists", { app.addTenant("acme"); });
    assertFails("system_tenant", {
        app.tenants.update(app.root, systemTenantId, UpdateTenantRequest("System", false));
    });
}

// Suspending a tenant ends its sessions and blocks logins.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto token = app.authentication.login(LoginRequest("acme", "admin", strongPassword), "x").token;
    app.tenants.update(app.root, acme.tenantId, UpdateTenantRequest("Acme", false));
    assertFails("not_authenticated", { app.authentication.authenticate(token); });
    assertFails("tenant_suspended", { app.signIn("acme", "admin"); });
}

// Permissions are enforced per role.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto viewer = app.addUser(acme, "vera", [app.roleId(acme, "Viewer")]);
    auto bucket = app.storage.createBucket(acme, CreateBucketRequest("logs"));
    assert(app.storage.listBuckets(viewer).length == 1);
    assertFails("forbidden", { app.storage.createBucket(viewer, CreateBucketRequest("x")); });
    assertFails("forbidden", { app.storage.uploadObject(viewer, bucket.id, UploadObjectRequest("x")); });
    assertFails("forbidden", { app.users.list(viewer); });
    assertFails("forbidden", { app.roles.list(viewer); });
    assert(app.search.search(viewer, "vera").length == 0);
}

// A user manager cannot grant, or take over, more than they hold.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto helpdesk = app.roles.create(acme, RoleRequest("Helpdesk", "", [
        Permission.userRead, Permission.userManage, Permission.roleManage
    ]));
    auto hank = app.addUser(acme, "hank", [helpdesk.id]);
    auto administrator = app.roleId(acme, "Administrator");

    assertFails("insufficient_privileges", {
        app.users.update(hank, hank.user.id, UpdateUserRequest("Hank", "", [administrator], true));
    });
    assertFails("insufficient_privileges", {
        app.users.create(hank, CreateUserRequest("mallory", "M", "", strongPassword, [administrator]));
    });
    assertFails("insufficient_privileges", {
        app.users.resetPassword(hank, acme.user.id, ResetPasswordRequest("another password"));
    });
    assertFails("insufficient_privileges", { app.users.remove(hank, acme.user.id); });
    assertFails("insufficient_privileges", {
        app.roles.update(hank, helpdesk.id, RoleRequest("Helpdesk", "", [Permission.objectRead]));
    });
}

// Tenants always keep an administrator, and nobody locks themselves out.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    assertFails("own_account", { app.users.remove(acme, acme.user.id); });
    assertFails("own_account", {
        app.users.update(acme, acme.user.id, UpdateUserRequest("A", "", acme.user.roleIds, false));
    });
    assertFails("last_administrator", {
        app.users.update(acme, acme.user.id, UpdateUserRequest("A", "", [], true));
    });
    app.addUser(acme, "second", acme.user.roleIds);
    app.users.update(acme, acme.user.id, UpdateUserRequest("A", "", [], true));
}

// Built-in and assigned roles are protected.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    assertFails("built_in_role", { app.roles.remove(acme, app.roleId(acme, "Viewer")); });
    auto role = app.roles.create(acme, RoleRequest("Auditor", "", [Permission.bucketRead]));
    assertFails("role_exists", { app.roles.create(acme, RoleRequest("auditor", "", [])); });
    auto user = app.addUser(acme, "ann", [role.id]);
    assertFails("role_in_use", { app.roles.remove(acme, role.id); });
    app.users.remove(acme, user.user.id);
    app.roles.remove(acme, role.id);
}

// Changing the password keeps this session, ends the others and invalidates the old password.
unittest {
    enum newPassword = "an entirely new one";
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    assert(acme.user.mustChangePassword);
    auto other = app.authentication.login(LoginRequest("acme", "admin", strongPassword), "x").token;
    auto current = app.authentication.login(LoginRequest("acme", "admin", strongPassword), "x").token;
    auto actor = app.authentication.authenticate(current);

    assertFails("wrong_password", {
        app.authentication.changePassword(actor, ChangePasswordRequest("wrong", newPassword));
    });
    assertFails("password_too_short", {
        app.authentication.changePassword(actor, ChangePasswordRequest(strongPassword, "short"));
    });
    assertFails("password_unchanged", {
        app.authentication.changePassword(actor, ChangePasswordRequest(strongPassword, strongPassword));
    });
    app.authentication.changePassword(actor, ChangePasswordRequest(strongPassword, newPassword));

    assert(!app.authentication.authenticate(current).user.mustChangePassword);
    assertFails("not_authenticated", { app.authentication.authenticate(other); });
    assertFails("invalid_credentials", { app.signIn("acme", "admin"); });
    app.signIn("acme", "admin", newPassword);
}

// Resetting a password ends all sessions and forces a change.
unittest {
    enum temporary = "temporary secret";
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    app.addUser(acme, "ann", []);
    auto token = app.authentication.login(LoginRequest("acme", "ann", strongPassword), "x").token;
    auto ann = app.authentication.authenticate(token);
    app.users.resetPassword(acme, ann.user.id, ResetPasswordRequest(temporary));
    assertFails("not_authenticated", { app.authentication.authenticate(token); });
    assert(app.signIn("acme", "ann", temporary).user.mustChangePassword);
}

// Guessing is limited per account and address, and expires.
unittest {
    auto app = new Fixture;
    foreach (_; 0 .. 5) {
        assertFails("invalid_credentials", { app.signIn("system", "admin", "wrong"); });
    }
    assertFails("too_many_attempts", { app.signIn("system", "admin"); });
    app.clock.now += 301;
    app.signIn("system", "admin");
}

// Sessions expire and can be ended.
unittest {
    auto app = new Fixture;
    auto request = LoginRequest("system", "admin", strongPassword);
    auto token = app.authentication.login(request, "x").token;
    app.authentication.logout(app.authentication.authenticate(token));
    assertFails("not_authenticated", { app.authentication.authenticate(token); });
    token = app.authentication.login(request, "x").token;
    app.clock.now += 3601;
    assertFails("not_authenticated", { app.authentication.authenticate(token); });
}

// Notifications go to the right people, respect settings and are limited.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto viewer = app.addUser(acme, "vera", [app.roleId(acme, "Viewer")]);
    auto outsider = app.addUser(acme, "olga", []);
    app.storage.createBucket(acme, CreateBucketRequest("logs"));
    auto received = app.notifications.list(viewer);
    assert(received.unread == 1 && received.items[0].type == NotificationType.bucketCreated);
    assert(received.items[0].subject == "logs");
    assert(app.notifications.list(acme).items.length == 0);
    assert(app.notifications.list(outsider).items.length == 0);
    assertFails("not_found", { app.notifications.markRead(outsider, received.items[0].id); });
    app.notifications.markAllRead(viewer);
    assert(app.notifications.list(viewer).unread == 0);

    foreach (index; 0 .. 105) {
        app.storage.createBucket(acme, CreateBucketRequest("bucket-" ~ index.to!string));
    }
    assert(app.notifications.list(viewer).items.length == 100);

    app.profile.updateSettings(viewer, UpdateSettingsRequest("de", "sap_horizon", false));
    auto newest = app.notifications.list(viewer).items[0].id;
    app.storage.createBucket(acme, CreateBucketRequest("silent"));
    assert(app.notifications.list(viewer).items[0].id == newest);
    // Security notifications ignore the setting.
    app.users.update(acme, viewer.user.id, UpdateUserRequest("Vera", "", [app.roleId(acme, "Editor")], true));
    assert(app.notifications.list(viewer).items[0].type == NotificationType.rolesChanged);
}

// Search covers all types the caller may read.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto bucket = app.storage.createBucket(acme, CreateBucketRequest("admin-logs"));
    app.storage.uploadObject(acme, bucket.id, UploadObjectRequest("ADMIN.txt"));
    auto types = app.search.search(acme, " Admin ").map!(hit => hit.type).array;
    assert(types == ["bucket", "object", "user", "role"]);
    assert(app.search.search(app.root, "acme").map!(hit => hit.type).array == ["tenant"]);
    assert(app.search.search(acme, "a").length == 0);
}

// Input validation.
unittest {
    auto app = new Fixture;
    assertFails("required_field", { app.storage.createBucket(app.root, CreateBucketRequest("  ")); });
    assertFails("invalid_username", {
        app.users.create(app.root, CreateUserRequest("a b", "A", "", strongPassword, []));
    });
    assertFails("password_contains_username", {
        app.users.create(app.root, CreateUserRequest("horse", "A", "", strongPassword, []));
    });
    assertFails("invalid_language", {
        app.profile.updateSettings(app.root, UpdateSettingsRequest("fr", "sap_horizon", true));
    });
    assertFails("invalid_tenant_name", { app.addTenant("../etc"); });
}
