# gdc-bigquery-service

Multi-tenant BigQuery-style service (GDC-style), written in D with vibe.d and uim-framework. The web pages
are rendered by the service with Tabler and htmx. An SAP Fiori 3 user interface with OpenUI5 is available
under `/ui5/`.

Queries are **simulated**: the service checks that the tables in a query exist and returns sample rows.
To execute SQL, implement `IQueryEngine` and pass it to `QueryService` in `backend/source/app.d`.

## Features

- Datasets, tables, queries and a query history with results
- Multi-tenancy: every tenant has its own users, roles, datasets, tables and queries
- Login, forced change of temporary passwords, password change and reset, limited login attempts
- User and role management with individual permissions; built-in roles Administrator, Editor and Viewer
- Collapsible sidebars: navigation on the left, help for the current page and notifications on the right
- Header with central search, notifications and user menu (profile, settings, password, help)
- Help topics and information about version, storage and languages
- 30 languages: the official languages of the NATO member states, and Japanese
- Light, dark and high-contrast themes
- Storage in memory, files, MongoDB or PostgreSQL

## Structure

| Path | Content |
| --- | --- |
| `backend/source/` | D service in hexagonal architecture under `uim/gdc/bigquery/`; `app.d` connects the parts |
| `backend/views/`, `backend/public/` | Templates (compiled in) and static files of the web pages |
| `backend/i18n/` | Texts of both user interfaces (compiled in) |
| `backend/config/`, `tests/`, `docs/`, `scripts/` | Configuration, tests, architecture, update of Tabler and htmx |
| `frontend/` | OpenUI5 application, served by the backend under `/ui5/` |
| `approuter/`, `mta.yaml` | Optional entry point and deployment for SAP BTP / Cloud Foundry |
| `k8s/`, `Containerfile` | Container and Kubernetes deployment |

Architecture: [UML](backend/docs/uml.md), [NAF v4](backend/docs/naf.md). `observability/` and
`storagetransfer/` are separate services.

## Local run

Needs `dmd`, `dub`, and the client libraries of OpenSSL and PostgreSQL (`libssl-dev` and `libpq-dev` on Ubuntu
24.04), whichever storage is used.

```bash
cd backend
ADMIN_PASSWORD='choose a password' dub run
```

Open <http://localhost:8080> and sign in with tenant `system`, user `admin` and that password. You then have
to choose your own. Without `ADMIN_PASSWORD`, a random password is written to the log on the first start.

Work with data in a tenant of its own: create it under *Tenants*, sign out, and sign in there.

The web pages need no other server. Under `/ui5/`, the browser loads OpenUI5 from `sdk.openui5.org`. To host it
elsewhere, change `frontend/index.html` and `ui5Origin`.

## Configuration

Environment variables override `backend/config/default.json` (or the file named by `CONFIG_FILE`).

| Variable | Default | Meaning |
| --- | --- | --- |
| `PORT`, `BIND` | `8080`, `127.0.0.1` | Address to listen on; `BIND=0.0.0.0` accepts other computers |
| `TLS_CERT`, `TLS_KEY` | | Certificate chain and private key (PEM files); with both, the service speaks HTTPS |
| `STORAGE` | `file` | `memory`, `file`, `mongodb` or `postgres`, see below |
| `DATA_DIR` | `data/store` | Directory for `file`; empty selects `memory` |
| `MONGODB_URL`, `POSTGRES_URL` | | Database; only read from the environment, never from the file |
| `PUBLIC_DIR` | `public` | Static files of the web pages |
| `FRONTEND_DIR` | `../frontend` | OpenUI5 application; empty switches `/ui5/` off |
| `UI5_ORIGIN` | `https://sdk.openui5.org` | Origin from which OpenUI5 may be loaded |
| `COOKIE_SECURE` | `true` | Set to `false` only for plain HTTP on a host other than `localhost` |
| `SESSION_HOURS` | `8` | Lifetime of a session |
| `MAX_REQUEST_BYTES` | `10485760` | Largest accepted request |
| `ADMIN_USERNAME`, `ADMIN_PASSWORD` | `admin`, random | First administrator; only used on the first start |

### Storage

| `STORAGE` | Data |
| --- | --- |
| `memory` | Lost when the service stops |
| `file` | One JSON file per entity under `DATA_DIR` |
| `mongodb` | One collection per kind, for example `MONGODB_URL=mongodb://user:password@host/bigquery` |
| `postgres` | One table per kind, for example `POSTGRES_URL=postgresql://user:password@host/bigquery` |

Collections and tables are created when needed; the names of tables start with `gdc_bigquery_`. The service keeps
everything in memory as well and writes each change through before it answers. If that fails, the change is undone
and the answer is 503 (`storage_unavailable`). Changing `STORAGE` does not move existing data.

### Languages

The language comes from the settings of the user, and before the login from the browser. The texts are in
`backend/i18n/i18n_<language>.properties`; `i18n.properties` is the English original. To add a language, add its
file, an entry in `domain/enumerations/language.d` and one in `frontend/manifest.json` (twice);
`node --test frontend/test/` finds what is missing. Texts must not contain `'`; use `’`.

The translations other than English and German were generated and not checked by native speakers.

## API

All paths except `/healthz`, `/v1/languages` and `/v1/auth/*` need a token (`Authorization: Bearer ...`). Users with a
temporary password have to change it first. Errors have the form `{"code": "...", "statusMessage": "..."}`.

| Path | Methods |
| --- | --- |
| `/healthz`, `/v1/languages` | GET |
| `/v1/auth/token`, `/v1/auth/login` (cookie, for browsers), `/v1/auth/logout` | POST |
| `/v1/me` | GET |
| `/v1/me/password` | POST |
| `/v1/me/profile`, `/v1/me/settings` | PUT |
| `/v1/datasets`, `/v1/datasets/:id` | GET, POST; DELETE (empty datasets only) |
| `/v1/tables[?datasetId=]`, `/v1/tables/:id` | GET, POST; DELETE |
| `/v1/jobs/query` | POST |
| `/v1/jobs`, `/v1/jobs/:id` (with result) | GET |
| `/v1/users`, `/v1/users/:id`, `/v1/users/:id/password` | GET, POST; PUT, DELETE; POST |
| `/v1/permissions`, `/v1/roles`, `/v1/roles/:id` | GET; GET, POST; PUT, DELETE |
| `/v1/tenants`, `/v1/tenants/:id` (system tenant only) | GET, POST; PUT |
| `/v1/notifications`, `/:id/read`, `/read-all`, `/:id` | GET; POST; POST; DELETE |
| `/v1/search?q=` | GET |

```bash
URL=http://localhost:8080
TOKEN=$(curl -s $URL/v1/auth/token -H 'content-type: application/json' \
  -d '{"tenant":"acme","username":"loader","password":"..."}' | jq -r .token)
api() { curl -s -H "Authorization: Bearer $TOKEN" -H 'content-type: application/json' "$@"; }

DATASET_ID=$(api $URL/v1/datasets -d '{"name":"security_analytics","location":"EU"}' | jq -r .id)
api $URL/v1/tables \
  -d "{\"datasetId\":\"$DATASET_ID\",\"name\":\"events\",\"schema\":\"id STRING, severity STRING\"}"
api $URL/v1/jobs/query -d '{"sql":"SELECT * FROM security_analytics.events","maxResults":2}'
```

### Changes from version 0.2

- The web pages are at `/`; the OpenUI5 application moved to `/ui5/`.
- The service only listens on `127.0.0.1` unless `BIND` is set.
- Existing files in `DATA_DIR` are used as before.

### Changes from version 0.1

- Every `/v1` call needs a token.
- Dataset and table names may only contain letters, digits and `_`.
- Unknown ids return 404 and duplicates 409 instead of 400.
- `GET /v1/jobs` no longer contains `columns` and `rows`; use `GET /v1/jobs/:id`.

## Limits

- Run exactly one instance: sessions are kept in memory, and one process owns the
  data, also in a database. A restart signs everybody out.
- The last 1000 queries per tenant are kept.
- Failed logins are counted per account and client address. Behind a proxy all clients share one address, so
  somebody guessing passwords can block an account for five minutes.
- Without `TLS_CERT` and `TLS_KEY`, terminate TLS in front of the service.

## Tests

```bash
cd backend && dub test              # use cases and adapters
dub build && ./tests/http_test.sh   # API and web pages, needs curl and jq
python3 tests/check_layers.py       # imports between the layers
node --test ../frontend/test/       # translations
```

With empty databases, the adapters and the whole service are tested on them, too:

```bash
TEST_MONGODB_URL=mongodb://localhost/test1 TEST_POSTGRES_URL=postgresql://localhost/test1 dub test
STORAGE=mongodb MONGODB_URL=mongodb://localhost/test2 ./tests/http_test.sh
STORAGE=postgres POSTGRES_URL=postgresql://localhost/test2 ./tests/http_test.sh
```

## Container

```bash
podman build -t localhost/gdc-bigquery-service:0.3.0 -f Containerfile .
podman run --rm -p 8080:8080 -v gdc-bigquery:/var/lib/gdc-bigquery-service \
  -e ADMIN_PASSWORD='choose a password' localhost/gdc-bigquery-service:0.3.0
```

## Kubernetes

```bash
kubectl create secret generic gdc-bigquery-service --from-literal=admin-password='choose a password'
kubectl apply -f k8s/persistent-volume-claim.yaml -f k8s/deployment.yaml -f k8s/service.yaml \
  -f k8s/network-policy.yaml
kubectl port-forward svc/gdc-bigquery-service 8080:8080
```

For a database, set `STORAGE` in `k8s/deployment.yaml` and add `postgres-url` or `mongodb-url` to the secret. The
network policies only allow connections to pods in the same namespace (strict: none); add the database if it is
elsewhere.

With `k8s/network-policy-strict.yaml` instead, only pods labelled `access-gdc-bigquery=true` can call the
service:

```bash
kubectl patch deployment <CLIENT_DEPLOYMENT> \
  -p '{"spec":{"template":{"metadata":{"labels":{"access-gdc-bigquery":"true"}}}}}'
```

## SAP BTP / Cloud Foundry

`mbt build && cf deploy mta_archives/*.mtar` deploys the backend behind the approuter. The service manages its
own users, so the approuter only forwards requests and needs no XSUAA. Read the notes on persistent storage
and glibc in `mta.yaml` first.

The approuter only accepts requests that arrive over HTTPS. For a local test, put a TLS proxy in front that
sets `X-Forwarded-Proto: https`, and start the backend with `COOKIE_SECURE=false`.
