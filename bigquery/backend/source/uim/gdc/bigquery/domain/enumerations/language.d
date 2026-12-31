module uim.gdc.bigquery.domain.enumerations.language;

struct Language {
    /// Language tag, as used for `lang` in HTML and in the names of the text files.
    string code;
    /// Name in the language itself.
    string name;
}

enum defaultLanguage = "en";

/// The official languages of the NATO member states, and Japanese; sorted by name, Greek and Cyrillic last.
immutable Language[] supportedLanguages = [
    Language("cs", "Čeština"),
    Language("cnr", "Crnogorski"),
    Language("da", "Dansk"),
    Language("de", "Deutsch"),
    Language("et", "Eesti"),
    Language("en", "English"),
    Language("es", "Español"),
    Language("fr", "Français"),
    Language("hr", "Hrvatski"),
    Language("is", "Íslenska"),
    Language("it", "Italiano"),
    Language("lv", "Latviešu"),
    Language("lb", "Lëtzebuergesch"),
    Language("lt", "Lietuvių"),
    Language("hu", "Magyar"),
    Language("nl", "Nederlands"),
    Language("nb", "Norsk bokmål"),
    Language("pl", "Polski"),
    Language("pt", "Português"),
    Language("ro", "Română"),
    Language("sq", "Shqip"),
    Language("sk", "Slovenčina"),
    Language("sl", "Slovenščina"),
    Language("fi", "Suomi"),
    Language("sv", "Svenska"),
    Language("tr", "Türkçe"),
    Language("el", "Ελληνικά"),
    Language("bg", "Български"),
    Language("mk", "Македонски"),
    Language("ja", "日本語")
];

bool isSupportedLanguage(string code) @safe pure nothrow {
    foreach (language; supportedLanguages) {
        if (language.code == code) {
            return true;
        }
    }
    return false;
}
