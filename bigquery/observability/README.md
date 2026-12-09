# uim-gdc-observability

Minimal GDC-style observability service using D, vibe.d and uim-framework.

## Features

- `GET /healthz` readiness/liveness endpoint
- `POST /v1/events` ingest observability events
- `GET /v1/events` list ingested events
- `GET /v1/events/:id` read an event by ID
- `GET /v1/stats` get simple event counters

> This MVP stores events in memory only.

## Local run

```bash
cd observability
dub run
```

Environment variables:

- `PORT` (default: `8080`)
- `BIND` (default: `0.0.0.0`)

## Example API usage

```bash
curl -s http://localhost:8080/healthz

EVENT_ID=$(curl -s -X POST http://localhost:8080/v1/events \
  -H 'content-type: application/json' \
  -d '{"source":"gateway","severity":"WARN","message":"latency above threshold","traceId":"abc-123"}' | jq -r '.id')

curl -s http://localhost:8080/v1/events
curl -s http://localhost:8080/v1/events/${EVENT_ID}
curl -s http://localhost:8080/v1/stats
```

## Podman container

Build image:

```bash
cd observability
podman build -t localhost/uim-gdc-observability:0.1.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 localhost/uim-gdc-observability:0.1.0
```

## Kubernetes deployment

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/network-policy.yaml
```

Strict namespace-scoped policy variant (only pods with label `access-uim-gdc-observability=true` can call the service):

```bash
kubectl apply -f k8s/network-policy-strict.yaml
```

Port forward for local test:

```bash
kubectl port-forward svc/uim-gdc-observability 8080:8080
```
