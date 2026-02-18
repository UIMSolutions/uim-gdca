# gdc-idps-service

Minimal intrusion detection and prevention service (GDC-style) using D, vibe.d and `uim-framework`.

## Features

- `GET /healthz` readiness/liveness endpoint
- `POST /v1/events` submit security event
- `GET /v1/events` list events
- `GET /v1/events/:id` fetch one event
- `POST /v1/events/:id/ack` acknowledge and assign analyst
- `POST /v1/policies` create prevention policy
- `GET /v1/policies` list prevention policies
- `POST /v1/policies/:id/enable` enable policy
- `POST /v1/policies/:id/disable` disable policy
- `POST /v1/prevent` evaluate event against active policies

> This MVP stores events and policies in memory only and is intended as a foundation service skeleton.

## Local run

```bash
cd ipds
dub run
```

Default bind: `0.0.0.0:8080`

Environment variables:

- `PORT` (default: `8080`)
- `BIND` (default: `0.0.0.0`)

## Example API usage

```bash
curl -s http://localhost:8080/healthz

curl -s -X POST http://localhost:8080/v1/events \
  -H 'content-type: application/json' \
  -d '{"source":"waf","ruleId":"waf-942100","severity":"HIGH","description":"SQLi pattern"}'

curl -s -X POST http://localhost:8080/v1/policies \
  -H 'content-type: application/json' \
  -d '{"name":"Block SQLi","matchRuleId":"waf-942100","minSeverity":"MEDIUM","action":"BLOCK","enabled":true}'

curl -s -X POST http://localhost:8080/v1/prevent \
  -H 'content-type: application/json' \
  -d '{"eventId":"<EVENT_ID>"}'
```

## Podman container

Build image:

```bash
cd ipds
podman build -t localhost/gdc-idps-service:0.1.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 localhost/gdc-idps-service:0.1.0
```

## Kubernetes deployment

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/network-policy.yaml
```

Strict namespace-scoped policy variant (only pods with label `access-gdc-idps=true` can call the service):

```bash
kubectl apply -f k8s/network-policy-strict.yaml
```

Label an allowed client workload template:

```bash
kubectl label deployment <CLIENT_DEPLOYMENT> access-gdc-idps=true --overwrite
```

Port forward for local test:

```bash
kubectl port-forward svc/gdc-idps-service 8080:8080
```
