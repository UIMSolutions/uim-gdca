module uim.gdc.bigquery.persistence.storages.file_document_store;

import std.algorithm.searching : endsWith;
import std.conv : octal;
import std.file : SpanMode, dirEntries, exists, mkdirRecurse, readText, removeFile = remove, rename,
    setAttributes, write;
import std.path : buildPath;

import uim.gdc.bigquery.ports.storages.document_store;

/// One file per document: `<directory>/<kind>/<partition>/<id>.json`.
class FileDocumentStore : IDocumentStore {
private:
    string directory;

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
    }

    void load(string kind, void delegate(string content) @safe receive) @trusted {
        auto root = buildPath(directory, kind);
        createPrivateDirectory(root);
        foreach (entry; dirEntries(root, SpanMode.depth)) {
            if (entry.isFile && entry.name.endsWith(".json")) {
                try {
                    receive(readText(entry.name));
                } catch (Exception e) {
                    throw new Exception("cannot read " ~ entry.name ~ ": " ~ e.msg, e);
                }
            }
        }
    }

    void put(string kind, string partition, string id, string content) @safe {
        auto parent = buildPath(directory, kind, partition);
        createPrivateDirectory(parent);
        auto target = buildPath(parent, id ~ ".json");
        // Write aside and rename, so that a crash never leaves a half-written document.
        auto temporary = target ~ ".tmp";
        write(temporary, content);
        rename(temporary, target);
    }

    void remove(string kind, string partition, string id) @safe {
        auto path = buildPath(directory, kind, partition, id ~ ".json");
        if (path.exists) {
            removeFile(path);
        }
    }
}
