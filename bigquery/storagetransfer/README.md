# uim-gdc-storagetransfer

Minimal GDC-style Storage Transfer Service using D, vibe.d and uim-framework.

## Features

- `GET /healthz` readiness/liveness endpoint
- `POST /v1/transfers` create transfer jobs
- `GET /v1/transfers` list transfer jobs
- `GET /v1/transfers/:id` get transfer job details
- `POST /v1/transfers/:id/cancel` cancel non-completed transfer jobs
- `GET /v1/stats` get transfer counters

> This MVP stores transfer jobs in memory only.

## Local run

```bash
cd storagetransfer
dub run
```

Environment variables:

- `PORT` (default: `8080`)
- `BIND` (default: `0.0.0.0`)

## Example API usage

```bash
curl -s http://localhost:8080/healthz

TRANSFER_ID=$(curl -s -X POST http://localhost:8080/v1/transfers \
  -H 'content-type: application/json' \
  -d '{"sourceUri":"gs://src-bucket/path/","destinationUri":"gs://dst-bucket/path/","overwrite":true}' | jq -r '.id')

curl -s http://localhost:8080/v1/transfers
curl -s http://localhost:8080/v1/transfers/${TRANSFER_ID}
curl -s http://localhost:8080/v1/stats
```

## Podman container

Build image:

```bash
cd storagetransfer
podman build -t localhost/uim-gdc-storagetransfer:0.1.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 localhost/uim-gdc-storagetransfer:0.1.0
```

## Kubernetes deployment

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/network-policy.yaml
```

Strict namespace-scoped policy variant (only pods with label `access-uim-gdc-storagetransfer=true` can call the service):

```bash
kubectl apply -f k8s/network-policy-strict.yaml
```

Port forward for local test:

```bash
kubectl port-forward svc/uim-gdc-storagetransfer 8080:8080
```
