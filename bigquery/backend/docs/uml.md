# UML

## Components

Dependencies point inwards. Only `app.d` knows both ports and adapters.

```mermaid
flowchart LR
    browser[Browser with htmx] -->|HTML, session cookie| web
    ui[OpenUI5 application] -->|JSON, session cookie| rest
    client[Other programs] -->|JSON, bearer token| rest
    subgraph backend
        web[presentation/web] --> ports
        rest[presentation/rest] --> ports
        application[application] -. implements use cases .-> ports[ports]
        application --> domain[domain]
        ports --> domain
        persistence[persistence] -. implements .-> ports
        infrastructure[infrastructure] -. implements .-> ports
    end
    persistence --> files[(DATA_DIR)]
    persistence --> mongodb[(MongoDB)]
    persistence --> postgres[(PostgreSQL)]
```

`backend/tests/check_layers.py` checks the imports between the layers.

## Domain

```mermaid
classDiagram
    Tenant "1" *-- "1..*" User
    Tenant "1" *-- "3..*" Role
    Tenant "1" *-- "*" Dataset
    Tenant "1" *-- "*" QueryJob
    Dataset "1" o-- "*" Table
    User "*" -- "*" Role
    User "1" *-- "0..100" Notification
    Tenant : name
    Tenant : active
    User : username
    User : passwordHash
    User : mustChangePassword
    User : language
    User : theme
    Role : permissions
    Role : builtIn
    Dataset : location
    Table : schema
    QueryJob : sql
    QueryJob : columns
    QueryJob : rows
    Notification : type
    Notification : read
```

## Use cases and ports

```mermaid
classDiagram
    class IRepository~T~ {
        <<interface>>
        get(partition, id) T
        list(partition) T[]
        save(entity)
        remove(partition, id)
    }
    class IDocumentStore {
        <<interface>>
        load(kind, receive)
        put(kind, partition, id, content)
        remove(kind, partition, id)
    }
    class ITexts {
        <<interface>>
        text(language, key, arguments) string
    }
    class IQueryEngine {
        <<interface>>
        execute(tenantId, sql, useLegacySql, maxResults) QueryResult
    }
    class ISessionStore {
        <<interface>>
    }
    class IPasswordHasher {
        <<interface>>
    }
    IRepository <|.. MemoryRepository
    MemoryRepository <|-- DocumentRepository
    DocumentRepository --> IDocumentStore
    IDocumentStore <|.. FileDocumentStore
    IDocumentStore <|.. MongoDocumentStore
    IDocumentStore <|.. PostgresDocumentStore
    ITexts <|.. PropertyTexts
    WebPages --> ITexts
    IQueryEngine <|.. SimulatedQueryEngine
    ISessionStore <|.. MemorySessionStore
    IPasswordHasher <|.. Pbkdf2PasswordHasher
    CatalogService --> IRepository
    QueryService --> IRepository
    QueryService --> IQueryEngine
    SearchService --> IRepository
    NotificationService --> IRepository
    AuthenticationService --> ISessionStore
    AuthenticationService --> IPasswordHasher
    AuthenticationService --> IdentityDirectory
    UserManagementService --> IdentityDirectory
    RoleManagementService --> IdentityDirectory
    TenantManagementService --> IdentityDirectory
    IdentityDirectory --> IRepository
```

Each service implements an interface in `ports/usecases/` (`CatalogService` implements `ICatalog`, and so on).
`BigQueryApi` and `WebPages` only know these interfaces.

## Storing a change

```mermaid
sequenceDiagram
    participant S as Use case
    participant R as DocumentRepository
    participant D as IDocumentStore
    S->>R: save(entity)
    R->>R: change in memory
    R->>D: put(kind, partition, id, json)
    alt stored
        D-->>S: done
    else failed
        D-->>R: exception
        R->>R: undo in memory
        R-->>S: StorageException (HTTP 503)
    end
```

## Running a query

```mermaid
sequenceDiagram
    participant C as Client
    participant A as BigQueryApi
    participant S as AuthenticationService
    participant Q as QueryService
    participant E as IQueryEngine
    C->>A: POST /v1/jobs/query
    A->>S: authenticate(token)
    S-->>A: Principal (user, tenant, permissions)
    A->>Q: run(principal, request)
    Q->>Q: require job.run, find referenced tables
    Q->>Q: require table.read, check tables of the tenant
    Q->>E: execute(tenantId, sql, ...)
    E-->>Q: QueryResult
    Q-->>A: QueryJob (stored)
    A-->>C: 200
```
