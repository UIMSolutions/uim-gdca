module uim.gdc.cloudstorage.ports.services.system;

interface IClock {
    /// UTC with fixed width, so that values sort chronologically as strings.
    string nowIso8601() @safe;
    long nowUnix() @safe;
}

interface IIdentifierGenerator {
    string generate() @safe;
}
