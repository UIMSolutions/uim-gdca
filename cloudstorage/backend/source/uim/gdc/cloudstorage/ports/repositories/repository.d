module uim.gdc.cloudstorage.ports.repositories.repository;

/**
 * Driven port for one kind of entity.
 *
 * Every access names a partition, which always contains the tenant id. There is
 * deliberately no way to look an entity up by id alone, so a use case cannot
 * reach into another tenant by accident.
 */
interface IRepository(T) {
    /// Throws `NotFoundException` if the partition does not contain the id.
    T get(string partition, string id) @safe;
    T[] list(string partition) @safe;
    /// Creates or replaces the entity in `entity.partition`.
    void save(T entity) @safe;
    void remove(string partition, string id) @safe;
}
