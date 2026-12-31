module usecase_tests;

import std.algorithm.iteration : map;
import std.algorithm.searching : canFind;
import std.array : array;
import std.conv : to;

import fixture;
import uim.gdc.bigquery;

@safe:

// Tenants cannot see or touch each other's data, not even with known ids.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto globex = app.addTenant("globex");
    auto dataset = app.catalog.createDataset(acme, CreateDatasetRequest("sales"));
    auto table = app.catalog.createTable(acme, CreateTableRequest(dataset.id, "orders", "id STRING"));
    auto job = app.queries.run(acme, QueryRequest("SELECT * FROM sales.orders"));

    assert(app.catalog.listDatasets(globex).length == 0);
    assert(app.catalog.listTables(globex).length == 0);
    assert(app.queries.list(globex).length == 0);
    assertFails("not_found", { app.catalog.listTables(globex, dataset.id); });
    assertFails("not_found", { app.catalog.deleteDataset(globex, dataset.id); });
    assertFails("not_found", { app.catalog.deleteTable(globex, table.id); });
    assertFails("not_found", { app.catalog.createTable(globex, CreateTableRequest(dataset.id, "t", "id STRING")); });
    assertFails("not_found", { app.queries.get(globex, job.id); });
    assertFails("query_dataset_not_found", { app.queries.run(globex, QueryRequest("SELECT * FROM sales.orders")); });
    assert(app.search.search(globex, "sales").length == 0);
    assert(app.search.search(app.root, "orders").length == 0);
    assertFails("not_found", { app.users.remove(globex, acme.user.id); });
    assertFails("not_found", {
        app.users.create(globex, CreateUserRequest("eve", "Eve", "", strongPassword, acme.user.roleIds));
    });
    // The same dataset name is free in another tenant.
    app.catalog.createDataset(globex, CreateDatasetRequest("SALES"));
    assertFails("dataset_exists", { app.catalog.createDataset(acme, CreateDatasetRequest("SALES")); });
}

// Datasets own their tables.
unittest {
    auto app = new Fixture;
    auto first = app.catalog.createDataset(app.root, CreateDatasetRequest("first", " us "));
    auto second = app.catalog.createDataset(app.root, CreateDatasetRequest("second", ""));
    assert(first.location == "US" && second.location == "EU");
    auto table = app.catalog.createTable(app.root, CreateTableRequest(first.id, "events", "id STRING"));
    assertFails("table_exists", {
        app.catalog.createTable(app.root, CreateTableRequest(first.id, "Events", "id STRING"));
    });
    assert(app.catalog.listTables(app.root).length == 1);
    assert(app.catalog.listTables(app.root, second.id).length == 0);
    // The table exists, but in the other dataset.
    assertFails("query_table_not_found", { app.queries.run(app.root, QueryRequest("SELECT 1 FROM second.events")); });

    assertFails("dataset_not_empty", { app.catalog.deleteDataset(app.root, first.id); });
    app.catalog.deleteTable(app.root, table.id);
    app.catalog.deleteDataset(app.root, first.id);
    assert(app.catalog.listDatasets(app.root) == [second]);
}

// Results are limited, jobs are listed newest first and the oldest ones are dropped.
unittest {
    auto app = new Fixture;
    assert(app.queries.run(app.root, QueryRequest("SELECT 1", false, 1)).totalRows == 1);
    assert(app.queries.run(app.root, QueryRequest("SELECT 2", false, 0)).maxResults == 100);
    assert(app.queries.run(app.root, QueryRequest("SELECT 3", false, uint.max)).maxResults == 10_000);
    auto last = app.queries.run(app.root, QueryRequest(" SELECT 4 "));
    assert(app.queries.list(app.root).map!(job => job.sql).array == ["SELECT 4", "SELECT 3", "SELECT 2"]);
    assert(app.queries.get(app.root, last.id) == last && last.createdBy == "admin" && last.rows.length == 2);
    assertFails("required_field", { app.queries.run(app.root, QueryRequest(" ")); });
}

// Table references are found wherever SQL allows them, and nowhere else.
unittest {
    static string[] names(string sql, bool legacySql = false) @safe {
        return referencedTables(sql, legacySql).map!(found => found.dataset ~ "." ~ found.table).array;
    }

    assert(names("SELECT 1").length == 0);
    assert(names("") .length == 0);
    assert(names("select * from\n\tSales.Orders;") == ["Sales.Orders"]);
    assert(names("SELECT * FROM `sales.orders` o, `sales`.items AS i WHERE o.id = i.id") == ["sales.orders", "sales.items"]);
    assert(names("SELECT * FROM a.b LEFT JOIN c.d ON b.x = d.x, e.f") == ["a.b", "c.d", "e.f"]);
    assert(names("SELECT * FROM a.b JOIN c.d USING (x, y) GROUP BY x, z.y") == ["a.b", "c.d"]);
    assert(names("SELECT * FROM (SELECT x, y FROM a.b) t, c.d") == ["a.b", "c.d"]);
    assert(names("SELECT * FROM (a.b JOIN c.d ON true)") == ["a.b", "c.d"]);
    assert(names("SELECT (SELECT max(x) FROM a.b), y FROM c.d WHERE z IN (SELECT z FROM e.f)") == ["a.b", "c.d", "e.f"]);
    assert(names("SELECT EXTRACT(YEAR FROM t.created), a IS DISTINCT FROM b FROM a.b t") == ["a.b"]);
    assert(names("SELECT * FROM a.b t, t.items, UNNEST(t.tags) AS tag") == ["a.b"]);
    assert(names("WITH x AS (SELECT 1 FROM a.b), y AS (SELECT * FROM x) SELECT * FROM y JOIN x ON true") == ["a.b"]);
    assert(names("SELECT ' from x.y', \"it\\\" from x.y\" -- from x.y\n /* from x.y */ FROM a.b # from x.y") == ["a.b"]);
    assert(names("SELECT * FROM [a.b]", true) == ["a.b"]);
    assert(names("SELECT [1, 2] FROM a.b") == ["a.b"]);
    assert(names("SELECT * FROM a.b UNION ALL SELECT * FROM a.b") == ["a.b"]);
    assert(names(")) FROM ((").length == 0);
    assertFails("invalid_table_reference", { names("SELECT * FROM orders"); });
    assertFails("invalid_table_reference", { names("SELECT * FROM project.sales.orders"); });
    assertFails("invalid_table_reference", { names("SELECT * FROM sales."); });
    assertFails("invalid_sql", { names("SELECT 'open"); });
    assertFails("invalid_sql", { names("SELECT 'open\\"); });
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
    auto dataset = app.catalog.createDataset(acme, CreateDatasetRequest("sales"));
    auto table = app.catalog.createTable(acme, CreateTableRequest(dataset.id, "orders", "id STRING"));
    assert(app.catalog.listDatasets(viewer).length == 1 && app.catalog.listTables(viewer).length == 1);
    assertFails("forbidden", { app.catalog.createDataset(viewer, CreateDatasetRequest("x")); });
    assertFails("forbidden", { app.catalog.deleteDataset(viewer, dataset.id); });
    assertFails("forbidden", { app.catalog.createTable(viewer, CreateTableRequest(dataset.id, "x", "id STRING")); });
    assertFails("forbidden", { app.catalog.deleteTable(viewer, table.id); });
    assertFails("forbidden", { app.queries.run(viewer, QueryRequest("SELECT 1")); });
    assertFails("forbidden", { app.users.list(viewer); });
    assertFails("forbidden", { app.roles.list(viewer); });
    assert(app.search.search(viewer, "vera").length == 0);

    // Running queries does not imply reading tables.
    auto runnerRole = app.roles.create(acme, RoleRequest("Runner", "", [Permission.jobRun]));
    auto runner = app.addUser(acme, "rita", [runnerRole.id]);
    app.queries.run(runner, QueryRequest("SELECT 1"));
    assertFails("forbidden", { app.queries.run(runner, QueryRequest("SELECT * FROM sales.orders")); });
    assertFails("forbidden", { app.queries.list(runner); });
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
        app.roles.update(hank, helpdesk.id, RoleRequest("Helpdesk", "", [Permission.jobRead]));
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
    auto role = app.roles.create(acme, RoleRequest("Auditor", "", [Permission.datasetRead]));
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
    app.catalog.createDataset(acme, CreateDatasetRequest("logs"));
    auto received = app.notifications.list(viewer);
    assert(received.unread == 1 && received.items[0].type == NotificationType.datasetCreated);
    assert(received.items[0].subject == "logs");
    assert(app.notifications.list(acme).items.length == 0);
    assert(app.notifications.list(outsider).items.length == 0);
    assertFails("not_found", { app.notifications.markRead(outsider, received.items[0].id); });
    app.notifications.markAllRead(viewer);
    assert(app.notifications.list(viewer).unread == 0);

    foreach (index; 0 .. 105) {
        app.catalog.createDataset(acme, CreateDatasetRequest("dataset_" ~ index.to!string));
    }
    assert(app.notifications.list(viewer).items.length == 100);

    app.profile.updateSettings(viewer, UpdateSettingsRequest("de", "sap_horizon", false));
    auto newest = app.notifications.list(viewer).items[0].id;
    app.catalog.createDataset(acme, CreateDatasetRequest("silent"));
    assert(app.notifications.list(viewer).items[0].id == newest);
    // Security notifications ignore the setting.
    app.users.update(acme, viewer.user.id, UpdateUserRequest("Vera", "", [app.roleId(acme, "Editor")], true));
    assert(app.notifications.list(viewer).items[0].type == NotificationType.rolesChanged);
}

// Search covers all types the caller may read.
unittest {
    auto app = new Fixture;
    auto acme = app.addTenant("acme");
    auto dataset = app.catalog.createDataset(acme, CreateDatasetRequest("admin_logs"));
    app.catalog.createTable(acme, CreateTableRequest(dataset.id, "ADMINS", "id STRING"));
    app.queries.run(acme, QueryRequest("SELECT *\nFROM admin_logs.admins"));
    auto hits = app.search.search(acme, " Admin ");
    assert(hits.map!(hit => hit.type).array == ["dataset", "table", "job", "user", "role"]);
    assert(hits[1].datasetId == dataset.id && hits[2].title == "SELECT * FROM admin_logs.admins");
    assert(app.search.search(app.root, "acme").map!(hit => hit.type).array == ["tenant"]);
    assert(app.search.search(acme, "a").length == 0);
}

// Input validation.
unittest {
    auto app = new Fixture;
    assertFails("required_field", { app.catalog.createDataset(app.root, CreateDatasetRequest("  ")); });
    assertFails("invalid_name", { app.catalog.createDataset(app.root, CreateDatasetRequest("a.b")); });
    assertFails("invalid_username", {
        app.users.create(app.root, CreateUserRequest("a b", "A", "", strongPassword, []));
    });
    assertFails("password_contains_username", {
        app.users.create(app.root, CreateUserRequest("horse", "A", "", strongPassword, []));
    });
    assertFails("invalid_language", {
        app.profile.updateSettings(app.root, UpdateSettingsRequest("xx", "sap_horizon", true));
    });
    app.profile.updateSettings(app.root, UpdateSettingsRequest("ja", "sap_horizon", true));
    assert(app.profile.get(app.signIn("system", "admin")).settings.language == "ja");
    assertFails("invalid_tenant_name", { app.addTenant("../etc"); });
}
