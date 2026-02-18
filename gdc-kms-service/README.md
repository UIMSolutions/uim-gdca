# gdc-kms-service

Minimal key management service (GDC-style) using D, vibe.d and `uim-framework`.

## Features

- `GET /healthz` readiness/liveness endpoint
- `POST /v1/keys` create key metadata
- `GET /v1/keys` list keys
- `GET /v1/keys/:id` fetch key metadata
- `POST /v1/keys/:id/rotate` rotate key metadata version
- `DELETE /v1/keys/:id` delete key metadata

> This MVP stores keys in memory only and is intended as a foundation service skeleton.

## Local run

```bash
cd gdc-kms-service
dub run
```

Default bind: `0.0.0.0:8080`

Environment variables:

- `PORT` (default: `8080`)
- `BIND` (default: `0.0.0.0`)

## Example API usage

```bash
curl -s http://localhost:8080/healthz

curl -s -X POST http://localhost:8080/v1/keys \
  -H 'content-type: application/json' \
  -d '{"name":"payment-key","algorithm":"AES-256-GCM","length":32}'

curl -s http://localhost:8080/v1/keys
```

## Podman container

Build image:

```bash
cd gdc-kms-service
podman build -t localhost/gdc-kms-service:0.1.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 localhost/gdc-kms-service:0.1.0
```

## Kubernetes deployment

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
```

Port forward for local test:

```bash
kubectl port-forward svc/gdc-kms-service 8080:8080
```