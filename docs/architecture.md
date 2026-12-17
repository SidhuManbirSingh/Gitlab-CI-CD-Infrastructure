# GitLab CI/CD Monitoring Stack

## Section 1 — Stack Overview

GitLab CE is a self-hosted DevOps platform that provides Git repository management, CI/CD pipelines, issue tracking, and merge request workflows. It allows development teams to manage the entire software development lifecycle in one platform.

PostgreSQL serves as the primary database backend for GitLab. It stores all application data such as user accounts, project metadata, issues, merge requests, and CI/CD pipeline information.

GitLab Runner is a separate execution agent responsible for processing CI/CD pipeline jobs. It receives tasks from the GitLab server and executes them in isolated environments, such as containers or virtual machines.

---

## Section 2 — Component Architecture

The architecture of the system consists of three main components: GitLab CE, PostgreSQL, and GitLab Runner.

GitLab CE acts as the *main application server*. It provides the web interface, repository management, authentication, CI/CD orchestration, and API endpoints.

PostgreSQL functions as the *backend database server*. It stores all persistent application data required for GitLab to function.

GitLab Runner operates as an *independent service* responsible for executing CI/CD jobs defined in project pipelines. It communicates with the GitLab server to receive jobs and report results.

These components are separated to improve scalability, security, and reliability. By separating the GitLab Runner from the main GitLab application, CI/CD workloads can be scaled independently without affecting the core GitLab service. This also isolates job execution from the main application environment, reducing potential security risks.

---

## Section 3 — Network Design

The network configuration ensures that only necessary services are exposed externally while internal components communicate securely within the Docker network.

GitLab requires several ports to be accessible. HTTP (port 80) allows users to access the GitLab web interface through a browser. HTTPS (port 443) is used for secure web traffic. SSH (port 22) is required for developers who clone and push repositories using Git over SSH.

PostgreSQL does not have any externally exposed ports. This design prevents direct access to the database from outside the container network, significantly reducing security risks. Only the GitLab application container can communicate with the PostgreSQL database internally.

This network design follows the principle of least exposure by limiting external access only to services that users must interact with. 

**GitLab**

  ├── HTTP (80)

  ├── HTTPS (443)

  └── SSH (22)

**PostgreSQL**

  └── Internal only (not exposed)

---

## Section 4 — Storage Design

Persistent storage volumes are used to ensure that critical data is not lost when containers restart or are recreated.

| Data Volume Name | Why it Needs Persistence |
|------------------|--------------------------|
| **gitlab_data** | Stores GitLab repositories and application data. Losing this volume would result in the loss of all project code and repository history. |
| **gitlab_logs** | Contains GitLab log files used for debugging, monitoring, and auditing system activity. |
| **gitlab_config** | Stores GitLab configuration files so that settings remain consistent across container restarts. |
| **postgres_data** | Holds the PostgreSQL database files that store all GitLab application data. Losing this volume would mean losing the entire database. |
| **runner_config** | Stores GitLab Runner configuration, including the runner registration token and settings required for CI/CD job execution. |

## Section 5 — Security Analysis

1. No hardcoded passwords — all credentials via environment variables
2. PostgreSQL not exposed externally
3. GitLab Runner uses a registration token to authenticate with GitLab
4. SSH on non-standard port (2222) reduces automated attack attempts

## Section 6 — Scalability

GitLab Runner is the easiest thing to scale and we can register multiple runners for parallel pipeline execution. PostgreSQL can be scaled with read replicas. GitLab CE itself would require shared storage (like NFS or S3) for true horizontal scaling.

---

## Section 7 — Kubernetes Architecture (Level 3)

### Overview

The entire stack has been migrated from Docker Compose to Kubernetes to provide self-healing, declarative infrastructure management. All base manifests live in `k8s/base/` and are applied together via Kustomize:

```bash
kubectl apply -k k8s/base/
```

### Namespace Isolation

Resources are separated into dedicated namespaces:

- **`gitlab` namespace** — core GitLab CE, PostgreSQL, GitLab Runner, Prometheus, Grafana, NetworkPolicies, and the sample `sample-api` microservice.
- **`logging` namespace** — EFK centralized logging stack (Elasticsearch, Fluent Bit DaemonSet, Kibana).
- **`cert-manager` namespace** — automated TLS certificate issuance via `ClusterIssuer` (`minikube-issuer`).

```text
gitlab (namespace)
├── Deployments:     gitlab, postgres, gitlab-runner, prometheus, grafana, sample-api
├── Services:        gitlab-service (ClusterIP:80), gitlab-ssh-service (NodePort:30022),
│                    postgres-service (ClusterIP:5432), prometheus-service (ClusterIP:9090),
│                    grafana-service (ClusterIP:80), sample-api-service (ClusterIP:80)
├── Ingress:         gitlab-ingress (nginx + cert-manager TLS -> gitlab.local, grafana.local)
├── ConfigMaps:      gitlab-config, prometheus-config, gitlab-runner-config
├── Secrets:         gitlab-secrets, gitlab-tls
├── RBAC:            ServiceAccounts (prometheus, gitlab-runner), ClusterRole/Role & Bindings
├── NetworkPolicies: postgres-network-policy, gitlab-runner-network-policy
└── PVCs:            gitlab-config-pvc, gitlab-logs-pvc, gitlab-data-pvc,
                     postgres-pvc, runner-config-pvc, prometheus-data-pvc, grafana-data-pvc
```

All PVC-backed Deployments use `strategy: type: Recreate` to prevent `ReadWriteOnce` volume mount deadlocks during rollouts.

### Production Feature 1 — Health Probes

All three Kubernetes probe types are configured on the GitLab deployment to guarantee continuous availability, alongside `livenessProbe` and `readinessProbe` on PostgreSQL, Prometheus, Grafana, GitLab Runner, and `sample-api`:

| Probe | Path | Purpose |
|---|---|---|
| **startupProbe** | `/-/health` | Grants up to 10 minutes on first boot for DB migrations to complete before Kubernetes considers the pod failed. |
| **livenessProbe** | `/-/health` | Automatically restarts the container if the Puma server becomes unresponsive. |
| **readinessProbe** | `/-/readiness` | Removes the pod from the Service load balancer's Endpoints list if it is not ready to serve traffic, preventing bad requests from reaching a booting pod. |

GitLab probes use `timeoutSeconds: 15` to accommodate the resource-constrained Minikube environment.

### Production Feature 2 — Resource Limits

Explicit CPU and memory `requests` and `limits` are defined on every pod to prevent noisy-neighbor resource exhaustion:

| Component | Memory Request | Memory Limit | CPU Request | CPU Limit |
|---|---|---|---|---|
| **GitLab CE** | 4 Gi | 8 Gi | 1000m (1 core) | 3000m (3 cores) |
| **PostgreSQL** | 512 Mi | 1 Gi | 250m | 1000m |
| **GitLab Runner** | 256 Mi | 1 Gi | 200m | 1000m |
| **Prometheus** | 256 Mi | 1 Gi | 200m | 500m |
| **Grafana** | 256 Mi | 512 Mi | 100m | 500m |

### Credentials & Secrets Management

All passwords and tokens are stored in a Kubernetes `Secret` object (`gitlab-secrets`, templated by `k8s/base/secrets.yaml.example`) and injected into pods via `secretKeyRef`, including `postgres-password`, `gitlab-root-password`, `runner-token`, and `grafana-admin-password`. They never appear in tracked manifests or image layers.

### Persistent Storage

Data durability across pod restarts is guaranteed using `PersistentVolumeClaims` backed by Minikube's default `standard` StorageClass:

| PVC | Mount Point | Capacity |
|---|---|---|
| `gitlab-config-pvc` | `/etc/gitlab` | 2 Gi |
| `gitlab-logs-pvc` | `/var/log/gitlab` | 5 Gi |
| `gitlab-data-pvc` | `/var/opt/gitlab` | 10 Gi |
| `postgres-pvc` | `/var/lib/postgresql/data` | 5 Gi |
| `runner-config-pvc` | `/etc/gitlab-runner` | 1 Gi |
| `prometheus-data-pvc` | `/prometheus/` | 5 Gi |
| `grafana-data-pvc` | `/var/lib/grafana` | 2 Gi |

### Ingress, TLS & Internal Networking

Pods communicate over Kubernetes' internal DNS:
- GitLab connects to PostgreSQL via `postgres-service.gitlab.svc.cluster.local:5432`.
- GitLab Runner connects to GitLab via `gitlab-service.gitlab.svc.cluster.local:80`.
- Grafana queries Prometheus via `http://prometheus-service:9090`.

External HTTP/HTTPS access is routed through the **NGINX Ingress Controller** (`gitlab-ingress`) with TLS certificates issued automatically by **cert-manager** (`ClusterIssuer: minikube-issuer`):
- `https://gitlab.local` → `gitlab-service:80`
- `https://grafana.local` → `grafana-service:80`
- Git over SSH is exposed via `gitlab-ssh-service` (`NodePort: 30022`).
- For local browser access without modifying `/etc/hosts`, `./scripts/deploy-k8s.sh` opens unified `kubectl port-forward` tunnels (`localhost:8080` for GitLab, `3000` for Grafana, `9090` for Prometheus, `5601` for Kibana).

---

## Section 8 — Monitoring Stack (Prometheus & Grafana)

- **Prometheus** (`prom/prometheus:v3.2.1`) runs with a dedicated `prometheus` `ServiceAccount` bound to `ClusterRole/gitlab-prometheus-node-viewer` (`nodes`, `nodes/metrics`, `nodes/proxy`, `nodes/stats`, `pods`, `services`, `endpoints`).
- Dynamic `kubernetes_sd_configs` (`role: node`) discover Minikube nodes and kubelet/cAdvisor endpoints automatically without hardcoded IPs.
- Static service targets scrape GitLab (`gitlab-service.gitlab.svc.cluster.local:80/-/metrics`) and the sample microservice (`sample-api-service.gitlab.svc.cluster.local:80/metrics`).
- **Grafana** (`grafana/grafana:11.5.2`) visualizes cluster, GitLab, and microservice metrics using `http://prometheus-service:9090` as its data source, with admin credentials pulled from `gitlab-secrets`.

---

## Section 9 — Centralized Logging (EFK Stack)

Deployed into the `logging` namespace via Helm values in `k8s/logging/`:
- **Fluent Bit** (`fluent-bit-values.yaml`) — lightweight C-based `DaemonSet` tailing container logs on every node and shipping them in `Logstash_Format On` (`logstash-*` indices).
- **Elasticsearch** (`es-values.yaml`) — single-node store with JVM heap capped (`-Xmx1g -Xms1g`) for local cluster stability.
- **Kibana** (`kibana-values.yaml`) — web UI for searching, filtering, and visualizing pod and pipeline logs.

---

## Section 10 — Security Hardening (NetworkPolicy & Kubernetes Executor)

- **Kubernetes NetworkPolicies** (`k8s/base/network-policy.yaml`):
  - `postgres-network-policy` restricts TCP port `5432` ingress strictly to pods labeled `app: gitlab` in the `gitlab` namespace, and limits egress to DNS (`kube-system:53`).
  - `gitlab-runner-network-policy` denies all inbound traffic to the runner pod and restricts egress to GitLab (`80`/`443`), DNS (`53`), and Kubernetes API / container registries (`443`/`6443`/`8443`), blocking direct database access.
- **GitLab Runner Kubernetes Executor** (`k8s/base/runner.yaml` & `rbac.yaml`):
  - Eliminates the privileged `/var/run/docker.sock` host mount.
  - Uses a scoped `gitlab-runner` `ServiceAccount` + `Role` (`gitlab-runner-executor`) to spin up isolated, ephemeral Kubernetes pods per CI/CD job.

---

## Section 11 — Sample Microservice & Multi-Stage CI/CD

The `app/` directory contains a Python **FastAPI** microservice (`sample-api`) with `/`, `/health`, `/metrics` (Prometheus counter & histogram), and `/api/items` endpoints, unit tests (`app/tests/test_main.py`), a non-root `Dockerfile`, and a Kubernetes manifest (`app/k8s/deployment.yaml`). The root `.gitlab-ci.yml` defines a four-stage pipeline (`lint` → `test` → `build` → `deploy`) that runs linting (`ruff`), unit tests (`pytest`), rootless container builds (`kaniko`), and automated rollout to Minikube.