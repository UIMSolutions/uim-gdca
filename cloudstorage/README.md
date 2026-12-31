# gdc-cloudstorage-service

Multi-tenant Cloud Storage-style object service (GDC-style) with a [vibe.d](https://vibed.org) backend and an OpenUI5 (SAP Fiori 3) user interface.

- Buckets and objects, strictly separated per tenant
- Sign-in, password change, user and role management with permissions
- Tenant management for the operator (`system` tenant)
- Notifications, central search, help, profile and settings, in English and German

## Local run

Needs a D compiler, dub and the OpenSSL headers.

```bash
cd cloudstorage/backend
ADMIN_PASSWORD='choose a password' dub run
```

Open <http://localhost:8080> and sign in with tenant `system`, user `admin` and that password. It is temporary and has to be changed at once. Without `ADMIN_PASSWORD` a password is generated and logged once. The variable is only read when the data directory is empty.

Then create a tenant under *Tenants* and sign in to it with its administrator.

The browser loads OpenUI5 from `sdk.openui5.org`. To host it yourself, change the URL in `frontend/index.html` and `ui5Origin`.

## Configuration

Defaults are in `backend/config/default.json`; environment variables take precedence.

| Variable | Default | Meaning |
|---|---|---|
| `PORT`, `BIND` | `8080`, `0.0.0.0` | Listening address |
| `DATA_DIR` | `data/store` | Persistent data; empty keeps everything in memory |
| `FRONTEND_DIR` | `../frontend` | User interface; empty serves only the API |
| `UI5_ORIGIN` | `https://sdk.openui5.org` | Origin allowed by the Content Security Policy |
| `COOKIE_SECURE` | `true` | `false` only for plain HTTP through a host other than localhost |
| `SESSION_HOURS` | `8` | Lifetime of a session |
| `MAX_REQUEST_BYTES` | `10485760` | Largest request, and so roughly the largest object |
| `ADMIN_USERNAME`, `ADMIN_PASSWORD` | `admin`, generated | First administrator |
| `CONFIG_FILE` | `config/default.json` | Configuration file |

## API

All endpoints except `/healthz` and sign-in need a session. The tenant always comes from the session, never from the request.

```bash
TOKEN=$(curl -s http://localhost:8080/v1/auth/token -H 'content-type: application/json' \
  -d '{"tenant":"acme","username":"admin","password":"..."}' | jq -r .token)

BUCKET_ID=$(curl -s http://localhost:8080/v1/buckets -H "Authorization: Bearer $TOKEN" \
  -H 'content-type: application/json' \
  -d '{"name":"audit-logs","location":"EU","storageClass":"STANDARD"}' | jq -r .id)

curl -s http://localhost:8080/v1/buckets/$BUCKET_ID/objects -H "Authorization: Bearer $TOKEN" \
  -H 'content-type: application/json' \
  -d '{"objectName":"log.json","contentType":"application/json","payload":"{}"}'
```

| Endpoint | Permission |
|---|---|
| `GET /healthz` | none |
| `POST /v1/auth/login` (cookie), `POST /v1/auth/token` (bearer) | none |
| `POST /v1/auth/logout` | signed in |
| `GET /v1/me`, `PUT /v1/me/profile`, `PUT /v1/me/settings`, `POST /v1/me/password` | signed in |
| `GET`, `POST /v1/buckets` | `bucket.read`, `bucket.write` |
| `GET`, `POST /v1/buckets/:id/objects` | `object.read`, `object.write` |
| `GET`, `DELETE /v1/buckets/:id/objects/:objectId` | `object.read`, `object.write` |
| `GET /v1/users` | `user.read` |
| `POST /v1/users`, `PUT`, `DELETE /v1/users/:id`, `POST /v1/users/:id/password` | `user.manage` |
| `GET /v1/roles` | `role.read` or `user.read` |
| `GET /v1/permissions` | `role.read` |
| `POST /v1/roles`, `PUT`, `DELETE /v1/roles/:id` | `role.manage` |
| `GET`, `POST /v1/tenants`, `PUT /v1/tenants/:id` | `tenant.manage`, `system` tenant only |
| `GET /v1/notifications`, `POST .../:id/read`, `POST .../read-all`, `DELETE .../:id` | signed in |
| `GET /v1/search?q=` | signed in; finds what the caller may read |

Object listings contain metadata only; fetch a single object for its payload. Errors have the form `{"code": "bucket_exists", "statusMessage": "..."}`, where `code` is stable.

Clients that use the cookie must send `X-Requested-With: XMLHttpRequest` with every request except `GET`.

## Limits

- Run one instance only: sessions are kept in memory and the data directory has a single owner. A restart signs everybody out.
- Payloads are UTF-8 text inside JSON; binary content is not supported.
- All data, including payloads, is also held in memory.
- Serve it through HTTPS outside of local development. The service itself speaks HTTP.
- Behind a proxy, the sign-in limit (five attempts in five minutes) counts all clients of an account together.

## Structure

- `backend/`: D service in hexagonal architecture, see [docs/uml.md](backend/docs/uml.md) and [docs/naf.md](backend/docs/naf.md)
- `frontend/`: OpenUI5 application, served by the backend
- `k8s/`: Kubernetes manifests

## Tests

```bash
cd backend && dub test            # business rules and adapters
dub build && ./tests/http_test.sh # running service, needs curl and jq
node --test ../frontend/test/     # translations are complete
```

## Podman container

Build image:

```bash
cd cloudstorage
podman build -t localhost/gdc-cloudstorage-service:0.2.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 -v gdc-cloudstorage:/data localhost/gdc-cloudstorage-service:0.2.0
```

## Kubernetes deployment

Set the first administrator password, then deploy:

```bash
kubectl create secret generic gdc-cloudstorage-admin --from-literal=password='choose a password'
kubectl apply -k k8s/base
```

Strict namespace-scoped policy variant (only pods with label `access-gdc-cloudstorage=true` can call the service):

```bash
kubectl apply -k k8s/overlays/strict
```

Label an allowed client workload template:

```bash
kubectl label deployment <CLIENT_DEPLOYMENT> access-gdc-cloudstorage=true --overwrite
```

Port forward for local test:

```bash
kubectl port-forward svc/gdc-cloudstorage-service 8080:8080
```
