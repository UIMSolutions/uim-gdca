// Run with: node --test frontend/test/
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../..", import.meta.url));
const read = (file) => readFileSync(join(root, file), "utf8");
const textsOf = (file) => read(file).split("\n").filter((line) => /^[^#=]+=/.test(line))
    .map((line) => [line.slice(0, line.indexOf("=")), line.slice(line.indexOf("=") + 1)]);
const files = (directory, extension) => readdirSync(join(root, directory), { recursive: true })
    .map((name) => join(directory, name))
    .filter((name) => name.endsWith(extension) && statSync(join(root, name)).isFile());

// Both user interfaces share these files; the backend serves them to OpenUI5.
const i18n = "backend/i18n";
const english = Object.fromEntries(textsOf(`${i18n}/i18n.properties`));
const supported = [...read("backend/source/uim/gdc/bigquery/domain/enumerations/language.d")
    .matchAll(/Language\("(\w+)"/g)].map(([, code]) => code);
// Names, which are the same in every language and only have to be in the English file.
const isName = (key) => /^(appTitle|sql|theme\.sap\w+|storage\.(mongodb|postgres))$/.test(key);
const placeholders = (text) => [...new Set(text.match(/\{\d\}/g))].sort();

function assertExists(key, file) {
    assert.ok(key in english, `${key} used in ${file}`);
}

test("there is one file per supported language", () => {
    assert.equal(supported.length, 30);
    assert.deepEqual(readdirSync(join(root, i18n)).sort(),
        supported.map((code) => code === "en" ? "i18n.properties" : `i18n_${code}.properties`).sort());
});

test("OpenUI5 knows the same languages", () => {
    const manifest = JSON.parse(read("frontend/manifest.json"));
    // English is the file without a code, and OpenUI5 calls Norwegian Bokmål "no".
    const names = { en: "", nb: "no" };
    const expected = supported.map((code) => names[code] ?? code).sort();
    assert.deepEqual([...manifest["sap.app"].i18n.supportedLocales].sort(), expected);
    assert.deepEqual([...manifest["sap.ui5"].models.i18n.settings.supportedLocales].sort(), expected);
});

for (const name of readdirSync(join(root, i18n))) {
    test(`${name} is complete`, () => {
        const texts = textsOf(`${i18n}/${name}`);
        assert.equal(new Set(texts.map(([key]) => key)).size, texts.length, "a key occurs twice");
        const translated = (keys) => keys.filter((key) => !isName(key)).sort();
        assert.deepEqual(translated(texts.map(([key]) => key)), translated(Object.keys(english)));
        for (const [key, text] of texts) {
            assert.ok(text.trim().length > 0, `${key} is empty`);
            assert.deepEqual(placeholders(text), placeholders(english[key]), key);
            // OpenUI5 treats it as an escape character and drops it.
            assert.ok(!text.includes("'"), `${key} contains '`);
        }
    });
}

test("every text used in a view exists", () => {
    for (const file of files("frontend/view", ".xml")) {
        for (const [, key] of read(file).matchAll(/i18n>([\w.]+)/g)) {
            assertExists(key, file);
        }
    }
    let used = 0;
    for (const file of [...files("backend/views", ".dt"), ...files("backend/source", ".d")]) {
        // Not "help." ~ topic, which is put together.
        for (const [, key] of read(file).matchAll(/\bpage\.t\("([\w.]+)"(?!\s*~)/g)) {
            assertExists(key, file);
            used++;
        }
    }
    assert.ok(used > 50);
});

test("every navigation item and help topic has its texts", () => {
    const navigation = "backend/source/uim/gdc/bigquery/presentation/web/navigation.d";
    const topics = [...read(navigation).matchAll(/HelpTopic\("(\w+)"/g)];
    assert.ok(topics.length > 0);
    for (const [, key] of topics) {
        assertExists(`help.${key}.title`, navigation);
        assertExists(`help.${key}.text`, navigation);
    }
    for (const [, key] of read(navigation).matchAll(/NavigationItem\("(\w+)"/g)) {
        assertExists(key, navigation);
    }
});

test("every backend error code is translated", () => {
    const pattern = /(?:Validation|NotFound|Conflict|Unauthenticated|Forbidden)Exception\(\s*"(\w+)"/g;
    for (const file of files("backend/source", ".d")) {
        for (const [, code] of read(file).matchAll(pattern)) {
            // Handled by showing the login page.
            if (code !== "not_authenticated") {
                assertExists(`error.${code}`, file);
            }
        }
    }
});
