module uim.gdc.bigquery.persistence.storages.postgres_document_store;

import dpq2.conv.to_d_types : as;
import vibe.db.postgresql : ConnectionException, PostgresClient, PostgresClientTimeoutException, QueryParams;

import uim.gdc.bigquery.ports.storages.document_store;

/// One table per kind: `gdc_bigquery_<kind> (partition, id, entity)`.
class PostgresDocumentStore : IDocumentStore {
private:
    enum maxConnections = 4;

    string url;
    PostgresClient client;

    static string tableOf(string kind) @safe pure nothrow {
        return "gdc_bigquery_" ~ kind;
    }

    void run(string sql, string[] arguments, void delegate(string value) @safe receive = null) @trusted {
        auto used = client;
        try {
            runWith(used, sql, arguments, receive);
        } catch (ConnectionException) {
            // For example after a restart of the server.
            runWith(renewed(used), sql, arguments, receive);
        } catch (PostgresClientTimeoutException e) {
            renewed(used);
            throw e;
        }
    }

    static void runWith(PostgresClient client, string sql, string[] arguments,
        void delegate(string value) @safe receive) {
        // Not "pickConnection": it resets broken connections, but then waits for the socket of the old one.
        auto connection = client.lockConnection();
        QueryParams query;
        query.sqlCommand = sql;
        query.argsFromArray(arguments);
        auto answer = connection.execParams(query);
        if (receive !is null) {
            foreach (index; 0 .. answer.length) {
                receive(answer[index][0].as!string);
            }
        }
    }

    /// Replaces the client and thereby all its connections, unless somebody else has already done that.
    PostgresClient renewed(PostgresClient broken) {
        if (client is broken) {
            client = new PostgresClient(url, maxConnections);
        }
        return client;
    }

public:
    this(string url) @trusted {
        this.url = url;
        client = new PostgresClient(url, maxConnections);
    }

    void load(string kind, void delegate(string content) @safe receive) @safe {
        // "json" and not "jsonb", because the latter rejects the character U+0000.
        run("CREATE TABLE IF NOT EXISTS " ~ tableOf(kind)
            ~ " (partition text NOT NULL, id text NOT NULL, entity json NOT NULL, PRIMARY KEY (partition, id))", null);
        run("SELECT entity::text FROM " ~ tableOf(kind), null, receive);
    }

    void put(string kind, string partition, string id, string content) @safe {
        run("INSERT INTO " ~ tableOf(kind) ~ " (partition, id, entity) VALUES ($1, $2, $3::json)"
            ~ " ON CONFLICT (partition, id) DO UPDATE SET entity = EXCLUDED.entity", [partition, id, content]);
    }

    void remove(string kind, string partition, string id) @safe {
        run("DELETE FROM " ~ tableOf(kind) ~ " WHERE partition = $1 AND id = $2", [partition, id]);
    }
}
