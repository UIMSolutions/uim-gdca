# NAF v4 description

Only the viewpoints that say something about this service are described.

## C1 Capability taxonomy

| Capability | Realized by |
| --- | --- |
| Manage datasets and tables | `CatalogService` |
| Run queries, keep results | `QueryService`, `IQueryEngine` (simulated) |
| Isolate tenants | `TenantManagementService`, partitioned `IRepository` |
| Control access | `AuthenticationService`, `UserManagementService`, `RoleManagementService` |
| Inform users | `Notifier`, `NotificationService` |
| Find information | `SearchService` |
| Speak the language of the user | `ITexts`, `PropertyTexts` |

## S1 Service taxonomy

| Service | Interface | Consumers |
| --- | --- | --- |
| BigQuery API | HTTP/JSON under `/v1` | OpenUI5 application, other programs |
| Web pages | HTML with Tabler and htmx under `/` | People |
| SAP Fiori user interface | OpenUI5 application under `/ui5/` | People |
| Health | `GET /healthz` | Kubernetes, Cloud Foundry |

## L2 Logical scenario

| Node | Tasks | Exchanges |
| --- | --- | --- |
| Operator (tenant `system`) | Sets up and suspends tenants | Tenant data, first administrator |
| Tenant administrator | Manages users and roles | Accounts, permissions |
| Editor, Viewer | Work with datasets, tables and queries | Metadata, SQL, results |

## P2 Resource structure

| Resource | Technology |
| --- | --- |
| Backend | D, vibe.d, uim-framework, OpenSSL; one process |
| Web pages | Diet templates, Tabler and htmx, served by the backend |
| SAP Fiori frontend | OpenUI5, loaded from `sdk.openui5.org` |
| Storage | Memory, JSON files in `DATA_DIR/<kind>/<partition>/`, MongoDB or PostgreSQL |
| Entry point | Kubernetes service, or the SAP approuter on Cloud Foundry |

## P4 Security functions

| Threat | Measure |
| --- | --- |
| Access to another tenant | Every repository access names the partition of the signed-in user's tenant |
| Stolen data directory | PBKDF2-HMAC-SHA256 with 600,000 iterations; sessions are never stored on disk |
| Password guessing | Five attempts in five minutes per account and address; equal effort for unknown users |
| Gaining permissions | Nobody can grant, or act on accounts with, permissions they do not have |
| Cross-site requests | `SameSite=Strict` cookie and a mandatory header: `HX-Request` for web pages, `X-Requested-With` for the API |
| Script injection | Escaping templates, Content Security Policy without inline scripts, `HttpOnly` cookie |
| Links that lead elsewhere after the login | Only local paths are accepted as destination |
| Stolen database password | Read from the environment only, not from the configuration file |
| Lockout | Each tenant keeps at least one active administrator |

Datasets, tables, SQL and results are stored unencrypted. Encrypt the volume or database if necessary.

## A1 Constraints

- One instance only; see *Limits* in the [README](../../README.md).
- All data has to fit into memory; storages are only read at the start.
- TLS is terminated in front of the service, or by it with `TLS_CERT` and `TLS_KEY`.
