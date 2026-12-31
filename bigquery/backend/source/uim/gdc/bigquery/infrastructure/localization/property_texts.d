module uim.gdc.bigquery.infrastructure.localization.property_texts;

import std.array : appender;
import std.ascii : isDigit;
import std.string : indexOf, lineSplitter, strip;

import uim.gdc.bigquery.domain.enumerations.language;
import uim.gdc.bigquery.ports.services.texts;

/**
 * Texts from `i18n/i18n_<language>.properties`, compiled into the program.
 *
 * `i18n.properties` is the English original and the fallback for missing texts. The files
 * are shared with the OpenUI5 application.
 */
class PropertyTexts : ITexts {
private:
    static immutable string[string] files;
    string[string][string] texts;

    shared static this() {
        string[string] content;
        static foreach (language; supportedLanguages) {
            content[language.code] = import(language.code == defaultLanguage
                ? "i18n.properties" : "i18n_" ~ language.code ~ ".properties");
        }
        files = cast(immutable) content;
    }

    static string[string] parse(string content) @safe {
        string[string] result;
        foreach (line; content.lineSplitter) {
            auto separator = line.indexOf('=');
            if (separator > 0 && line[0] != '#') {
                result[line[0 .. separator].strip()] = line[separator + 1 .. $].strip();
            }
        }
        return result;
    }

    static string fill(string pattern, string[] arguments) @safe {
        auto result = appender!string;
        size_t position;
        while (position < pattern.length) {
            // Arguments are not searched for placeholders themselves.
            if (position + 2 < pattern.length && pattern[position] == '{' && pattern[position + 1].isDigit
                && pattern[position + 2] == '}') {
                auto index = pattern[position + 1] - '0';
                if (index < arguments.length) {
                    result ~= arguments[index];
                }
                position += 3;
            } else {
                result ~= pattern[position++ .. position];
            }
        }
        return result.data;
    }

public:
    this() @safe {
        foreach (language; supportedLanguages) {
            texts[language.code] = parse(files[language.code]);
        }
    }

    string text(string language, string key, string[] arguments...) @safe {
        return fill(find(language, key, key), arguments);
    }

    string find(string language, string key, string fallback) @safe {
        foreach (candidate; [language, defaultLanguage]) {
            if (auto translations = candidate in texts) {
                if (auto found = key in *translations) {
                    return *found;
                }
            }
        }
        return fallback;
    }

    string source(string language) @safe {
        return files.get(language, null);
    }
}
