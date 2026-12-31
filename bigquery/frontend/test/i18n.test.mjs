// Run with: node --test frontend/test/
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../..", import.meta.url));
const read = (file) => readFileSync(join(root, file), "utf8");
const keysOf = (file) => read(file).split("\n").filter((line) => /^[^#=]+=/.test(line)).map((line) => line.split("=")[0]);
const files = (directory, extension) => readdirSync(join(root, directory), { recursive: true })
    .map((name) => join(directory, name))
    .filter((name) => name.endsWith(extension) && statSync(join(root, name)).isFile());

const english = keysOf("frontend/i18n/i18n.properties");

test("both languages have the same keys, each once", () => {
    assert.equal(new Set(english).size, english.length);
    assert.deepEqual(keysOf("frontend/i18n/i18n_de.properties").sort(), [...english].sort());
});

test("every text used in a view exists", () => {
    for (const file of files("frontend/view", ".xml")) {
        for (const [, key] of read(file).matchAll(/i18n>([\w.]+)/g)) {
            assert.ok(english.includes(key), `${key} used in ${file}`);
        }
    }
});

test("every backend error code is translated", () => {
    const pattern = /(?:Validation|NotFound|Conflict|Unauthenticated|Forbidden)Exception\(\s*"(\w+)"/g;
    for (const file of files("backend/source", ".d")) {
        for (const [, code] of read(file).matchAll(pattern)) {
            // Handled by showing the login page.
            if (code !== "not_authenticated") {
                assert.ok(english.includes(`error.${code}`), `${code} thrown in ${file}`);
            }
        }
    }
});
