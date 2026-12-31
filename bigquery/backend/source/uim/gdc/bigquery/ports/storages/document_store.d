module uim.gdc.bigquery.ports.storages.document_store;

/**
 * Driven port for a durable store of JSON documents.
 *
 * `kind` names the kind of entity ("datasets", "users", ...) and is a constant of the
 * application. Implementations may suspend the calling fiber.
 */
interface IDocumentStore {
    /// Passes every stored document of the kind to `receive`.
    void load(string kind, void delegate(string content) @safe receive) @safe;
    /// Creates or replaces. Has to be repeatable without a different outcome.
    void put(string kind, string partition, string id, string content) @safe;
    /// Does nothing if the document does not exist.
    void remove(string kind, string partition, string id) @safe;
}
