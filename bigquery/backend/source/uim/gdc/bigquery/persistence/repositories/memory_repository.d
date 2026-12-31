module uim.gdc.bigquery.persistence.repositories.memory_repository;

import std.array : array;

import uim.gdc.bigquery.domain.exceptions.errors;
import uim.gdc.bigquery.ports.repositories.repository;

class MemoryRepository(T) : IRepository!T {
private:
    T[string][string] partitions;

public:
    bool contains(string partition, string id) @safe {
        auto entities = partition in partitions;
        return entities !is null && (id in *entities) !is null;
    }

    T get(string partition, string id) @safe {
        if (auto entities = partition in partitions) {
            if (auto entity = id in *entities) {
                return *entity;
            }
        }
        throw new NotFoundException("not_found", T.stringof ~ " not found");
    }

    T[] list(string partition) @safe {
        if (auto entities = partition in partitions) {
            return (*entities).byValue.array;
        }
        return null;
    }

    void save(T entity) @safe {
        partitions.require(entity.partition)[entity.id] = entity;
    }

    void remove(string partition, string id) @safe {
        get(partition, id);
        partitions[partition].remove(id);
    }
}
