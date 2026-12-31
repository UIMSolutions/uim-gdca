module uim.gdc.cloudstorage.persistence.repositories.memory_repository;

import std.array : array;

import uim.gdc.cloudstorage.domain.exceptions.errors;
import uim.gdc.cloudstorage.ports.repositories.repository;

class MemoryRepository(T) : IRepository!T {
private:
    T[string][string] partitions;

public:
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
