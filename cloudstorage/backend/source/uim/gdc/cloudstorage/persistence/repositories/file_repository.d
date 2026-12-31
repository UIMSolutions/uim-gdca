module uim.gdc.cloudstorage.persistence.repositories.file_repository;

import std.algorithm.searching : endsWith;
import std.conv : octal;
import std.file : SpanMode, dirEntries, exists, mkdirRecurse, readText, removeFile = remove, rename,
    setAttributes, write;
import std.path : buildPath;

import vibe.data.json : deserializeJson, serializeToJsonString;

import uim.gdc.cloudstorage.persistence.repositories.memory_repository;

/**
 * Keeps all entities in memory and mirrors every change to
 * `<directory>/<partition>/<id>.json`, one file per entity.
 *
 * The directory must be owned by a single process: changes made by others are
 * only seen after a restart.
 */
class FileRepository(T) : MemoryRepository!T {
private:
    string directory;

    string pathOf(string partition, string id) @safe {
        return buildPath(directory, partition, id ~ ".json");
    }

    void load() @trusted {
        foreach (entry; dirEntries(directory, SpanMode.depth)) {
            if (entry.isFile && entry.name.endsWith(".json")) {
                try {
                    super.save(deserializeJson!T(readText(entry.name)));
                } catch (Exception e) {
                    throw new Exception("cannot read " ~ entry.name ~ ": " ~ e.msg, e);
                }
            }
        }
    }

    static void createPrivateDirectory(string path) @trusted {
        if (!path.exists) {
            mkdirRecurse(path);
            setAttributes(path, octal!700);
        }
    }

public:
    this(string directory) @safe {
        this.directory = directory;
        createPrivateDirectory(directory);
        load();
    }

    override void save(T entity) @safe {
        createPrivateDirectory(buildPath(directory, entity.partition));
        auto target = pathOf(entity.partition, entity.id);
        // Write aside and rename, so that a crash never leaves a half-written entity.
        auto temporary = target ~ ".tmp";
        write(temporary, serializeToJsonString(entity));
        rename(temporary, target);
        super.save(entity);
    }

    override void remove(string partition, string id) @safe {
        get(partition, id);
        removeFile(pathOf(partition, id));
        super.remove(partition, id);
    }
}
