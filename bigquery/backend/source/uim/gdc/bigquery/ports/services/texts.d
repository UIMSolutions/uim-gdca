module uim.gdc.bigquery.ports.services.texts;

/// Texts of the user interface in all supported languages.
interface ITexts {
    /// Replaces `{0}`, `{1}` ... in the text by the arguments. Unknown keys are returned unchanged.
    string text(string language, string key, string[] arguments...) @safe;
    /// Falls back to `fallback` instead of the key.
    string find(string language, string key, string fallback) @safe;
    /// All texts of the language in the properties format; null for unsupported languages.
    string source(string language) @safe;
}
