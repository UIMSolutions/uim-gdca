# gdc-bigquery-service

Minimal BigQuery-style query service (GDC-style) using D, vibe.d and uim-framework.

## Features

- `GET /healthz` readiness/liveness endpoint
- `POST /v1/datasets` create dataset metadata
- `GET /v1/datasets` list datasets
- `POST /v1/tables` create table metadata
- `GET /v1/tables` list tables
- `POST /v1/jobs/query` run simulated query job
- `GET /v1/jobs` list query jobs
- `GET /v1/jobs/:id` get query job details

> This MVP stores datasets, tables, and jobs in memory only.

## Local run

```bash
cd bigquery
dub run
```

Environment variables:

- `PORT` (default: `8080`)
- `BIND` (default: `0.0.0.0`)

## Example API usage

```bash
curl -s http://localhost:8080/healthz

DATASET_ID=$(curl -s -X POST http://localhost:8080/v1/datasets \
  -H 'content-type: application/json' \
  -d '{"name":"security_analytics","location":"EU"}' | jq -r '.id')

curl -s -X POST http://localhost:8080/v1/tables \
  -H 'content-type: application/json' \
  -d "{\"datasetId\":\"${DATASET_ID}\",\"name\":\"events\",\"schema\":\"id STRING, severity STRING\"}"

curl -s -X POST http://localhost:8080/v1/jobs/query \
  -H 'content-type: application/json' \
  -d '{"sql":"SELECT * FROM security_analytics.events LIMIT 2","maxResults":2}'
```

## Podman container

Build image:

```bash
cd bigquery
podman build -t localhost/gdc-bigquery-service:0.1.0 -f Containerfile .
```

Run container:

```bash
podman run --rm -p 8080:8080 localhost/gdc-bigquery-service:0.1.0
```

## Kubernetes deployment

```bash
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/network-policy.yaml
```

Strict namespace-scoped policy variant (only pods with label `access-gdc-bigquery=true` can call the service):

```bash
kubectl apply -f k8s/network-policy-strict.yaml
```

Label an allowed client workload template:

```bash
kubectl label deployment <CLIENT_DEPLOYMENT> access-gdc-bigquery=true --overwrite
```

Port forward for local test:

```bash
kubectl port-forward svc/gdc-bigquery-service 8080:8080
```
