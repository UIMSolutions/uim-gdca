# UML

## Components

Dependencies point inwards. Only `app.d` knows both ports and adapters.

```mermaid
flowchart LR
    ui[frontend: OpenUI5] -->|JSON, session cookie| http
    client[API clients] -->|JSON, bearer token| http
    subgraph backend
        http[presentation/http] --> application
        application[application: use cases] --> domain[domain: entities, policies]
        application --> ports[ports: interfaces]
        ports --> domain
        persistence[persistence: file, memory] -.implements.-> ports
        infrastructure[infrastructure: hashing, tokens, clock] -.implements.-> ports
    end
    persistence --> disk[(DATA_DIR)]
```

## Domain

```mermaid
classDiagram
    Tenant "1" --> "*" User
    Tenant "1" --> "*" Role
    Tenant "1" --> "*" BucketMetadata
    User "*" --> "*" Role : roleIds
    User "1" --> "*" Notification
    BucketMetadata "1" --> "*" StorageObject
    class Tenant { id; name; displayName; active }
    class User { username; passwordHash; active; mustChangePassword; language; theme }
    class Role { name; permissions; builtIn }
    class BucketMetadata { name; location; storageClass }
    class StorageObject { name; contentType; etag; size; payload }
    class Notification { type; subject; actor; read }
```

## A request

```mermaid
sequenceDiagram
    participant C as Client
    participant A as CloudStorageApi
    participant S as AuthenticationService
    participant U as Use case
    participant R as IRepository
    C->>A: request with cookie or bearer token
    A->>S: authenticate(token)
    S-->>A: Principal (user, tenant, permissions)
    A->>U: call(principal, input)
    U->>U: principal.require(permission)
    U->>R: get(principal.tenantId, id)
    R-->>U: entity, or NotFoundException
    U-->>C: result as JSON
```

## Tenant isolation

`IRepository` has no access by id alone: every call names a partition, which starts with the tenant id of the `Principal`. An id of another tenant is therefore simply not found.
