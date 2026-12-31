module uim.gdc.bigquery.persistence.storages.mongo_document_store;

import vibe.data.bson : Bson;
import vibe.data.json : parseJsonString;
import vibe.db.mongo.mongo : MongoClientSettings, MongoDatabase, connectMongoDB, parseMongoDBUrl;

import uim.gdc.bigquery.ports.storages.document_store;

/// One collection per kind, with documents of the form `{_id: "partition/id", entity: {...}}`.
class MongoDocumentStore : IDocumentStore {
private:
    enum defaultDatabase = "gdc_bigquery";
    enum defaultSocketTimeoutMS = 30_000;

    MongoDatabase database;

    static Bson keyOf(string partition, string id) @safe {
        return Bson(["_id": Bson(partition ~ "/" ~ id)]);
    }

    /// Runs a write command. The server reports failed writes in an otherwise successful reply.
    void run(string command, string kind, string field, Bson operation) @safe {
        // The command name must be the first field.
        auto request = Bson.emptyObject;
        request[command] = Bson(kind);
        request[field] = Bson([operation]);
        auto reply = database.runCommandChecked(request);
        foreach (problem; ["writeErrors", "writeConcernError"]) {
            if (!reply[problem].isNull) {
                throw new Exception(command ~ " failed: " ~ reply[problem].toString());
            }
        }
    }

public:
    this(string url) @safe {
        MongoClientSettings settings;
        if (!parseMongoDBUrl(settings, url)) {
            // Without the URL, which may contain a password.
            throw new Exception("MONGODB_URL is not a valid MongoDB URL");
        }
        if (settings.socketTimeoutMS <= 0) {
            settings.socketTimeoutMS = defaultSocketTimeoutMS;
        }
        auto name = settings.database.length > 0 ? settings.database : defaultDatabase;
        database = connectMongoDB(settings).getDatabase(name);
    }

    void load(string kind, void delegate(string content) @safe receive) @safe {
        foreach (document; database[kind].find()) {
            receive(document["entity"].toJson().toString());
        }
    }

    void put(string kind, string partition, string id, string content) @safe {
        // Not `replaceOne`: with `upsert` it expects ids of the type ObjectID.
        auto document = keyOf(partition, id);
        document["entity"] = Bson.fromJson(parseJsonString(content));
        run("update", kind, "updates", Bson([
            "q": keyOf(partition, id), "u": document, "upsert": Bson(true)
        ]));
    }

    void remove(string kind, string partition, string id) @safe {
        run("delete", kind, "deletes", Bson(["q": keyOf(partition, id), "limit": Bson(1)]));
    }
}
