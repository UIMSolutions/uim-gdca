module uim.gdc.bigquery.domain.services.query_analysis;

import std.algorithm.searching : canFind, startsWith;
import std.array : split;
import std.ascii : isAlphaNum, isWhite;
import std.string : indexOf;
import std.uni : toUpper;

import uim.gdc.bigquery.domain.exceptions.errors;
import uim.gdc.bigquery.domain.types.table_reference;

/**
 * Finds the tables a query reads, each once, in order of appearance.
 *
 * This is not a full SQL parser. It understands comments, literals, quoted names,
 * joins, comma-separated tables, subqueries and WITH clauses, which is enough to
 * check that the tables exist.
 */
TableReference[] referencedTables(string sql, bool legacySql = false) @safe {
    auto tokens = tokenize(sql, legacySql);
    auto localNames = commonTableNames(tokens);

    /// State of one level of parentheses.
    static struct Level {
        /// Inside a FROM clause, where a comma introduces another table.
        bool inFrom;
        /// The next name is a table.
        bool expectsTable;
        /// The next name is the alias of the table before.
        bool expectsAlias;
        /// FROM also occurs in functions, as in EXTRACT(YEAR FROM created).
        bool isQuery;
    }

    TableReference[] result;
    auto levels = [Level(false, false, false, true)];
    foreach (index, token; tokens) {
        auto level = &levels[$ - 1];
        auto next = index + 1 < tokens.length ? tokens[index + 1] : Token.init;

        if (token.isSymbol) {
            if (token.text == "(") {
                auto nested = level.expectsTable || next.isWord("SELECT", "WITH");
                levels ~= Level(level.expectsTable, level.expectsTable, false, nested);
                level.expectsAlias = level.expectsTable;
                level.expectsTable = false;
            } else if (token.text == ")") {
                if (levels.length > 1) {
                    levels = levels[0 .. $ - 1];
                }
            } else {
                level.expectsTable = token.text == "," && level.inFrom;
                level.expectsAlias = false;
            }
            continue;
        }
        if (token.isWord("FROM", "JOIN") && level.isQuery
            && !(index > 0 && tokens[index - 1].isWord("DISTINCT"))) {
            level.inFrom = level.expectsTable = true;
            level.expectsAlias = false;
            continue;
        }
        if (token.isWord("SELECT", "WHERE", "GROUP", "HAVING", "ORDER", "LIMIT", "QUALIFY", "WINDOW",
            "UNION", "INTERSECT", "EXCEPT", "SET", "WHEN")) {
            level.inFrom = level.expectsTable = level.expectsAlias = false;
            continue;
        }
        if (level.expectsTable) {
            level.expectsTable = false;
            level.expectsAlias = true;
            // Table functions such as UNNEST(...) read no stored table.
            if (next.isSymbol && next.text == "(" || token.isLiteral) {
                continue;
            }
            auto parts = token.text.split(".");
            if (localNames.canFind(parts[0].toUpper())) {
                continue;
            }
            if (parts.length != 2 || parts[0].length == 0 || parts[1].length == 0) {
                throw new ValidationException("invalid_table_reference",
                    "table reference must be dataset.table: " ~ token.text);
            }
            auto reference = TableReference(parts[0], parts[1]);
            if (!result.canFind(reference)) {
                result ~= reference;
            }
        } else if (level.expectsAlias && !token.isWord("AS")) {
            level.expectsAlias = false;
            // Later items may refer to columns of this table: FROM shop.orders o, o.items
            if (!token.isWord("ON", "USING", "LEFT", "RIGHT", "FULL", "INNER", "CROSS", "FOR", "TABLESAMPLE")) {
                localNames ~= token.text.toUpper();
            }
        }
    }
    return result;
}

private:

struct Token {
    enum Kind { symbol, name, quotedName, literal }

    Kind kind;
    string text;

    bool isSymbol() const @safe pure nothrow {
        return kind == Kind.symbol;
    }

    bool isLiteral() const @safe pure nothrow {
        return kind == Kind.literal;
    }

    /// Compares with keywords, which are never quoted.
    bool isWord(const string[] words...) const @safe {
        return kind == Kind.name && words.canFind(text.toUpper());
    }
}

/// Names defined by `WITH name AS (` and `, name AS (`.
string[] commonTableNames(const Token[] tokens) @safe {
    string[] result;
    foreach (index; 1 .. tokens.length < 3 ? 1 : tokens.length - 2) {
        auto previous = tokens[index - 1];
        auto introduced = previous.isWord("WITH", "RECURSIVE") || previous.isSymbol && previous.text == ",";
        if (introduced && tokens[index + 1].isWord("AS") && tokens[index + 2] == const Token(Token.Kind.symbol, "(")) {
            result ~= tokens[index].text.toUpper();
        }
    }
    return result;
}

Token[] tokenize(string sql, bool legacySql) @safe {
    static bool isNameCharacter(char c) @safe pure nothrow {
        return c.isAlphaNum || c == '_' || c == '$' || c == '@' || c >= 0x80;
    }

    Token[] tokens;
    size_t position;

    /// Returns the text up to the end mark and moves behind it.
    string readUntil(string endMark, bool allowsEscapes) @safe {
        auto start = position;
        while (position < sql.length) {
            if (allowsEscapes && sql[position] == '\\') {
                position += 2;
            } else if (sql[position .. $].startsWith(endMark)) {
                auto text = sql[start .. position];
                position += endMark.length;
                return text;
            } else {
                position++;
            }
        }
        throw new ValidationException("invalid_sql", "missing " ~ endMark ~ " in query");
    }

    while (position < sql.length) {
        auto rest = sql[position .. $];
        auto c = rest[0];
        if (c.isWhite) {
            position++;
        } else if (rest.startsWith("--") || c == '#') {
            auto end = rest.indexOf('\n');
            position = end < 0 ? sql.length : position + end + 1;
        } else if (rest.startsWith("/*")) {
            position += 2;
            readUntil("*/", false);
        } else if (c == '\'' || c == '"') {
            auto quote = rest.startsWith("'''") || rest.startsWith(`"""`) ? rest[0 .. 3] : rest[0 .. 1];
            position += quote.length;
            tokens ~= Token(Token.Kind.literal, readUntil(quote, true));
        } else if (c == '`' || legacySql && c == '[' || isNameCharacter(c)) {
            // A name may mix quoted and plain parts: `shop`.orders
            string name;
            auto quoted = false;
            while (position < sql.length) {
                auto current = sql[position];
                if (current == '`' || legacySql && current == '[') {
                    quoted = true;
                    position++;
                    name ~= readUntil(current == '`' ? "`" : "]", false);
                } else if (isNameCharacter(current) || current == '.') {
                    name ~= current;
                    position++;
                } else {
                    break;
                }
            }
            tokens ~= Token(quoted ? Token.Kind.quotedName : Token.Kind.name, name);
        } else {
            tokens ~= Token(Token.Kind.symbol, rest[0 .. 1]);
            position++;
        }
    }
    return tokens;
}
