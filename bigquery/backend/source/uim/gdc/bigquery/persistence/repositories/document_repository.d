module uim.gdc.bigquery.persistence.repositories.document_repository;

import vibe.core.log : logError;
import vibe.core.sync : TaskMutex;
import vibe.data.json : deserializeJson, serializeToJsonString;

import uim.gdc.bigquery.domain.exceptions.errors;
import uim.gdc.bigquery.persistence.repositories.memory_repository;
import uim.gdc.bigquery.ports.storages.document_store;

/**
 * Keeps all entities in memory and writes every change through to a document store.
 *
 * The change is made in memory first, without suspending the fiber. That keeps the checks of
 * the use cases valid, such as "is this name free?", although a database is slow: between
 * check and change no other request runs. The caller only continues once the change is
 * stored; if that fails, the change is undone and a `StorageException` thrown.
 *
 * The store must belong to a single process: changes made by others are only seen after a restart.
 */
class DocumentRepository(T) : MemoryRepository!T {
private:
    IDocumentStore store;
    string kind;
    /// Makes sure that the store receives the changes in order.
    TaskMutex writing;
    /// What the store contains.
    MemoryRepository!T stored;
    /// How often changes of an entity were undone, by partition and id.
    uint[string] undone;

    void write(string partition, string id) @safe {
        auto key = partition ~ "/" ~ id;
        auto undoneBefore = undone.get(key, 0);
        writing.lock();
        scope (exit) writing.unlock();
        if (undone.get(key, 0) != undoneBefore) {
            // An earlier change failed while this one was waiting, and both were undone.
            throw new StorageException("an earlier change of " ~ kind ~ "/" ~ key ~ " failed");
        }

        // Later changes may be included already. Writing them twice does no harm.
        auto exists = contains(partition, id);
        try {
            if (exists) {
                auto entity = get(partition, id);
                store.put(kind, partition, id, serializeToJsonString(entity));
                stored.save(entity);
            } else {
                store.remove(kind, partition, id);
                if (stored.contains(partition, id)) {
                    stored.remove(partition, id);
                }
            }
        } catch (Exception e) {
            undone[key] = undoneBefore + 1;
            if (stored.contains(partition, id)) {
                super.save(stored.get(partition, id));
            } else if (contains(partition, id)) {
                super.remove(partition, id);
            }
            logError("cannot store %s/%s: %s", kind, key, e.msg);
            throw new StorageException("cannot store " ~ kind ~ "/" ~ key ~ ": " ~ e.msg);
        }
    }

public:
    this(IDocumentStore store, string kind) @safe {
        this.store = store;
        this.kind = kind;
        writing = new TaskMutex;
        stored = new MemoryRepository!T;
        store.load(kind, (content) @safe {
            auto entity = deserializeJson!T(content);
            super.save(entity);
            stored.save(entity);
        });
    }

    override void save(T entity) @safe {
        super.save(entity);
        write(entity.partition, entity.id);
    }

    override void remove(string partition, string id) @safe {
        super.remove(partition, id);
        write(partition, id);
    }
}
