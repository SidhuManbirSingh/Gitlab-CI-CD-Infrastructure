# GitLab CI/CD Infrastructure — Self-Hosted DevOps Platform

## What This Project Is About

This project is a **complete, self-hosted DevOps platform** built from scratch using **Docker Compose** and **Kubernetes (Minikube)**. Instead of relying on cloud-hosted tools like GitHub Actions, Datadog, or Splunk, everything runs on your own infrastructure:

- **Host your own Git repositories and web UI** (just like a private GitHub) using **GitLab CE**.
- **Automatically lint, test, containerize, and deploy code** on every push using **GitLab Runner** and a multi-stage **CI/CD pipeline**.
- **Monitor cluster and application health** in real time with **Prometheus** and **Grafana**.
- **Collect and search all container logs** in one place using the **EFK Stack** (Elasticsearch, Fluent Bit, Kibana).

It also includes a real **Python FastAPI microservice** (`app/`) with `/health` and `/metrics` endpoints to demonstrate an end-to-end `lint -> test -> build -> deploy` workflow.

---

## Architecture & Visual Showcase

### Full Stack Overview

![Full Stack Architecture Overview](assets/architecture-overview.svg)

### Animated Architecture Walkthrough

> 🎬 **[Watch the animated architecture walkthrough (MP4)](assets/architecture-walkthrough.mp4)** — End-to-end animation of HTTPS ingress traffic, GitLab CE, PostgreSQL, ephemeral CI runner pods, Prometheus/Grafana metrics, and centralized logging.

### Multi-Stage CI/CD Pipeline (Kubernetes Executor)

![CI/CD Pipeline Flow](assets/cicd-pipeline.svg)

### Monitoring & Centralized Logging (Prometheus, Grafana & EFK)

![Prometheus and Grafana Monitoring](assets/monitoring-stack.svg)

![EFK Centralized Logging Stack](assets/efk-stack.svg)

### Network & Cluster Security

![Kubernetes NetworkPolicy and Isolation](assets/network-security.svg)

### Live Cluster Screenshots (`assets/screenshots/`)

| Component | Screenshot |
|---|---|
| **EFK — Kibana Log Discover** | ![Kibana Discover](assets/screenshots/efk-kibana-discover.png) |
| **EFK — Kibana Data Views** | ![Kibana Data Views](assets/screenshots/efk-kibana-data-views.png) |
| **EFK — Logstash Index Data** | ![Logstash Data in Kibana](assets/screenshots/efk-logstash-data.png) |
| **Grafana Metrics Dashboard** | ![Grafana Dashboard](assets/screenshots/grafana-dashboard.png) |
| **Prometheus Scrape Targets** | ![Prometheus Targets](assets/screenshots/prometheus-targets.png) |
| **GitLab Runner on Kubernetes** | ![GitLab Runner on Kubernetes](assets/screenshots/gitlab-runner-k8s.png) |

---

## Key Terms & Technologies Explained

If you are new to any of the tools in this repository, here is what each piece does in plain English:

| Term / Tool | What It Is & Why It Is Used Here |
|---|---|
| **GitLab CE** | **GitLab Community Edition** — the central self-hosted DevOps server. It stores Git repositories, manages users and merge requests, and coordinates CI/CD pipelines. |
| **GitLab Runner** | A separate worker agent that polls GitLab CE for jobs defined in `.gitlab-ci.yml` and runs them so heavy build/test workloads never slow down the main GitLab server. |
| **Kubernetes Executor** | The execution mode used by GitLab Runner in `k8s/base/runner.yaml`. Instead of mounting the host's `/var/run/docker.sock` (a security risk), every CI job spins up its own **isolated, ephemeral Kubernetes pod** and deletes it when finished. |
| **CI/CD Pipeline** | **Continuous Integration / Continuous Delivery** (`.gitlab-ci.yml`). Automatically runs `lint` (`ruff`) -> `test` (`pytest`) -> `build` (`kaniko`) -> `deploy` (`kubectl`) whenever code is pushed. |
| **Docker & Docker Compose** | Packages each service into portable containers. `docker/docker-compose.yml` lets you run GitLab, PostgreSQL, Runner, and NGINX locally with a single command. |
| **Kubernetes (Minikube)** | A container orchestrator that manages pod scheduling, self-healing restarts, health probes, and persistent storage. **Minikube** runs a single-node Kubernetes cluster locally. |
| **Kustomize** | Kubernetes' built-in configuration manager (`k8s/base/kustomization.yaml`) that lets you deploy all base manifests together with `kubectl apply -k k8s/base/`. |
| **PostgreSQL** | The relational database (`postgres:16-alpine`) storing GitLab's users, projects, issues, merge requests, and pipeline metadata. Never exposed outside the cluster (`ClusterIP`). |
| **NGINX & Cert-Manager** | **NGINX** acts as a reverse proxy (Docker Compose) or Ingress Controller (Kubernetes) routing external HTTP/HTTPS traffic. **Cert-Manager** automatically issues TLS certificates (`gitlab.local`, `grafana.local`). |
| **Prometheus** | A pull-based **metrics scraper** that collects CPU, memory, GitLab (`/-/metrics`), and FastAPI (`/metrics`) time-series data every 15 seconds. |
| **Grafana** | A **dashboard & visualization UI** that queries Prometheus (`http://prometheus-service:9090`) to display graphs for cluster health and app performance. |
| **EFK Stack** | **Elasticsearch + Fluent Bit + Kibana** — centralized logging. **Fluent Bit** (lightweight C DaemonSet) collects pod logs on every node, **Elasticsearch** indexes them, and **Kibana** lets you search them in a web UI. |
| **Kaniko** | A rootless container image builder used in `.gitlab-ci.yml` to build `app/Dockerfile` inside a Kubernetes pod without needing a Docker daemon. |
| **FastAPI Microservice** | The sample Python web service in `app/` with `/`, `/health`, `/metrics`, and `/api/items` endpoints used to verify the CI/CD pipeline and Prometheus scraping. |
| **RBAC** | **Role-Based Access Control** (`k8s/base/rbac.yaml`). Grants `prometheus` read-only node/pod metrics access and grants `gitlab-runner` permission to manage job pods in the `gitlab` namespace. |
| **NetworkPolicy** | Kubernetes firewall rules (`k8s/base/network-policy.yaml`) locking PostgreSQL port `5432` so only `app: gitlab` pods can connect, and blocking inbound traffic to `gitlab-runner`. |
| **PVC (PersistentVolumeClaim)** | Durable storage requests in Kubernetes so Git repositories, database tables, Prometheus metrics, and Grafana dashboards survive pod restarts. |

---

## Quick Start

### Option A — Kubernetes (Minikube) One-Command Bootstrap

Prerequisites: `minikube`, `kubectl`, Docker, and `helm` (if using `--with-logging`), with at least **8 GB RAM** and **4 CPUs** available.

```bash
# 1. Bootstrap Minikube (Calico CNI + Ingress + cert-manager + k8s/base/ + EFK + sample-api)
./scripts/bootstrap.sh --with-logging --with-app

# 2. Open localhost port-forwards for GitLab (8080), Grafana (3000), Prometheus (9090), Kibana (5601)
./scripts/deploy-k8s.sh
```

> **Note:** Update the placeholder passwords in `k8s/base/secrets.yaml` (copied from `k8s/base/secrets.yaml.example`) before deploying outside a local lab.

### Option B — Local Docker Compose

```bash
# 1. Initialize directories and permissions
./scripts/init.sh

# 2. Create docker/.env from docker/.env.example and populate docker/secrets/ from docker/secrets-example/
cp docker/.env.example docker/.env

# 3. Start the stack
docker compose -f docker/docker-compose.yml up -d
```

---

## Project Directory

```text
Gitlab-CI-CD-Infrastructure/
├── .gitlab-ci.yml                   # 4-stage CI/CD pipeline (lint -> test -> build -> deploy)
├── .gitignore                       # Ignores secrets, .env, SSL keys, backups, __pycache__
├── README.md                        # Project overview, glossary, and visual guide
├── project.pdf                      # Original project specification
│
├── app/                             # Sample Python FastAPI microservice
│   ├── Dockerfile                   # Non-root container image with healthcheck
│   ├── main.py                      # FastAPI app with /health, /metrics, /api/items
│   ├── requirements.txt             # Runtime dependencies
│   ├── requirements-dev.txt         # Dev/CI dependencies (pytest, ruff, httpx)
│   ├── k8s/
│   │   └── deployment.yaml          # Sample API Deployment + ClusterIP Service
│   └── tests/
│       └── test_main.py             # Unit tests for API & Prometheus metrics
│
├── assets/                          # Architecture SVGs, walkthrough video & screenshots
│   ├── architecture-overview.svg
│   ├── architecture-walkthrough.mp4
│   ├── cicd-pipeline.svg
│   ├── efk-stack.svg
│   ├── monitoring-stack.svg
│   ├── network-security.svg
│   └── screenshots/                 # EFK, Grafana, Prometheus, and Runner captures
│
├── docker/                          # Docker Compose deployment
│   ├── docker-compose.yml           # Orchestrates GitLab, Postgres, Runner, Nginx
│   ├── .env.example                 # Template for environment variables
│   ├── secrets/                     # Docker secrets (gitignored)
│   └── secrets-example/             # Example secret files for reference
│
├── k8s/                             # Kubernetes deployment
│   ├── base/                        # Kustomize base manifests (kubectl apply -k k8s/base/)
│   │   ├── kustomization.yaml       # Aggregates all base manifests
│   │   ├── namespace.yaml           # 'gitlab' namespace definition
│   │   ├── secrets.yaml.example     # Template for K8s secrets (secrets.yaml is gitignored)
│   │   ├── configmap.yaml           # GitLab Omnibus config
│   │   ├── cert-manager-issuer.yaml # ClusterIssuer for local HTTPS
│   │   ├── rbac.yaml                # Scoped ServiceAccounts & Roles (Prometheus, Runner)
│   │   ├── network-policy.yaml      # Pod-level firewall rules for Postgres & Runner
│   │   ├── postgres.yaml            # Postgres Deployment + Service + PVC
│   │   ├── gitlab.yaml              # GitLab Deployment + Services + Ingress + Probes
│   │   ├── runner.yaml              # Runner Deployment + Kubernetes Executor ConfigMap
│   │   ├── prometheus-config.yaml   # Dynamic K8s SD + GitLab & sample-api scrape jobs
│   │   ├── prometheus.yaml          # Prometheus Deployment + Service + PVC
│   │   └── grafana.yaml             # Grafana Deployment + Service + PVC
│   └── logging/                     # EFK Logging Stack Helm values
│       ├── es-values.yaml           # Elasticsearch custom Helm values
│       ├── kibana-values.yaml       # Kibana custom Helm values
│       └── fluent-bit-values.yaml   # Fluent Bit DaemonSet config
│
├── nginx/                           # Reverse proxy configuration for Docker Compose
│   ├── nginx.conf                   # HTTPS termination & proxy config
│   └── ssl/                         # SSL certificates (gitignored)
│
├── scripts/                         # Operational & automation scripts
│   ├── bootstrap.sh                 # One-command Minikube + stack bootstrap
│   ├── deploy-k8s.sh                # Unified localhost port-forwarding script
│   ├── init.sh                      # Directory & permission initialization
│   └── backup.sh                    # GitLab data + config backup script
│
├── docs/                            # Detailed project documentation
│   ├── architecture.md              # Component, network, storage, and security design
│   ├── deployment_guide.md          # Step-by-step deployment walkthrough
│   ├── backup_recovery.md           # Backup & disaster recovery procedures
│   ├── troubleshooting.md           # Known issues and resolutions
│   ├── future-improvements.md       # Completed upgrades & future roadmap
│   ├── implementing-https-and-ca.md # SSL/TLS migration notes
│   ├── implementing-data-scrapping-and-visualization.md # Prometheus & Grafana deep-dive
│   ├── implementing-logging.md      # EFK stack architecture & debugging notes
│   └── reference-image/             # Reference architecture & topology diagrams
│
└── img/                             # Raw evidence screenshots referenced by docs/
```

---

## Key Design Decisions

### Security
- **Zero host Docker socket mount** — `gitlab-runner` uses the **Kubernetes Executor** with a scoped `Role` (`gitlab-runner-executor`) to run each CI job in an isolated pod.
- **Kubernetes NetworkPolicies** — `postgres-network-policy` restricts port `5432` strictly to pods labeled `app: gitlab`; `gitlab-runner-network-policy` denies all inbound traffic.
- **Secrets isolation** — `docker/secrets/`, `docker/.env`, `k8s/base/secrets.yaml`, and `nginx/ssl/*.pem` are gitignored; templates are provided in `secrets-example/` and `secrets.yaml.example`.
- **Least-privilege RBAC & pinned image tags** — dedicated `ServiceAccount`s for Prometheus and GitLab Runner, with explicit version tags on every container image.

### Reliability & Operations
- **`Recreate` deployment strategy** on all `ReadWriteOnce` PVC-backed pods to prevent multi-attach deadlocks.
- **Full Kubernetes probes** (`startupProbe`, `livenessProbe`, `readinessProbe`) and explicit CPU/memory `requests`/`limits`.
- **Automated backup & restore** via `scripts/backup.sh` and [docs/backup_recovery.md](docs/backup_recovery.md).

---

## Documentation

| Document | Description |
|---|---|
| [docs/architecture.md](docs/architecture.md) | Component responsibilities, network design, storage strategy, monitoring, EFK, and security model |
| [docs/deployment_guide.md](docs/deployment_guide.md) | Step-by-step deployment for Docker Compose and Kubernetes |
| [docs/backup_recovery.md](docs/backup_recovery.md) | Backup automation and disaster recovery restore procedure |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Real issues encountered during setup and their resolutions |
| [docs/future-improvements.md](docs/future-improvements.md) | Completed milestones and upcoming roadmap |
| [docs/implementing-https-and-ca.md](docs/implementing-https-and-ca.md) | SSL/TLS and `cert-manager` migration notes |
| [docs/implementing-data-scrapping-and-visualization.md](docs/implementing-data-scrapping-and-visualization.md) | Prometheus scraping and Grafana dashboard integration |
| [docs/implementing-logging.md](docs/implementing-logging.md) | EFK stack deployment and debugging notes |
