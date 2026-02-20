# gdc-cloudstorage-service

Minimal Cloud Storage-style object service (GDC-style) using D, vibe.d and uim-framework.

## Features

- `GET /healthz` readiness/liveness endpoint
- `POST /v1/buckets` create bucket metadata
- `GET /v1/buckets` list buckets
- `POST /v1/buckets/:id/objects` upload object metadata + payload
- `GET /v1/buckets/:id/objects` list objects in bucket
- `GET /v1/buckets/:id/objects/:objectId` fetch one object
- `DELETE /v1/buckets/:id/objects/:objectId` delete object

> This MVP stores bucket/object metadata and payload in memory only.

## Local run

```bash
cd cloudstorage
dub run
```

Environment variables:

- `PORT` (default: `8080`)
- `BIND` (default: `0.0.0.0`)

## Example API usage

```bash
curl -s http://localhost:8080/healthz

BUCKET_ID=$(curl -s -X POST http://localhost:8080/v1/buckets \
  -H 'content-type: application/json' \
  -d '{"name":"audit-logs","location":"EU","storageClass":"STANDARD"}' | jq -r '.id')

OBJECT_ID=$(curl -s -X POST http://localhost:8080/v1/buckets/${BUCKET_ID}/objects \
  -H 'content-type: application/json' \
  -d '{"objectName":"log-2026-02-18.json","contentType":"application/json","payload":"{\"event\":\"login_failed\"}"}' | jq -r '.id')

curl -s http://localhost:8080/v1/buckets/${BUCKET_ID}/objects/${OBJECT_ID}
```

## Podman container

Build image:

```bash
cd cloudstorage
podman build -t localhost/gdc-cloudstorage-service:0.1.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 localhost/gdc-cloudstorage-service:0.1.0
```

## Kubernetes deployment

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/network-policy.yaml
```

Strict namespace-scoped policy variant (only pods with label `access-gdc-cloudstorage=true` can call the service):

```bash
kubectl apply -f k8s/network-policy-strict.yaml
```

Label an allowed client workload template:

```bash
kubectl label deployment <CLIENT_DEPLOYMENT> access-gdc-cloudstorage=true --overwrite
```

Kustomize one-command deploy modes:

```bash
# Baseline policy
kubectl apply -k k8s/base

# Strict policy
kubectl apply -k k8s/overlays/strict
```

Port forward for local test:

```bash
kubectl port-forward svc/gdc-cloudstorage-service 8080:8080
```
