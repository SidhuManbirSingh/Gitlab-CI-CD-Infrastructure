# Future Improvements & Roadmap

This document outlines the planned technical upgrades and feature sets to transition this project from a local Minikube environment to a production-grade enterprise architecture.

## Completed Upgrades

- ✅ **Python Microservice (`app/`) & Multi-Stage CI/CD (`.gitlab-ci.yml`)** — Added a FastAPI service with `/health` and `/metrics` endpoints, unit tests, non-root `Dockerfile`, Kubernetes `Deployment`/`Service`, Prometheus scrape target, and a 4-stage `lint -> test -> build -> deploy` pipeline.
- ✅ **Kubernetes NetworkPolicies & Kubernetes Executor** — Added `k8s/base/network-policy.yaml` isolating PostgreSQL (`5432` from `app: gitlab` only) and GitLab Runner, and migrated `gitlab-runner` off `/var/run/docker.sock` to scoped RBAC + ephemeral Kubernetes job pods.
- ✅ **One-Command Cluster Bootstrap (`scripts/bootstrap.sh`)** — Automated Minikube, Calico CNI, Ingress, `cert-manager`, Kustomize, and optional EFK + `sample-api` deployment.

## Upcoming Milestones

### 1. Infrastructure-as-Code (IaC): Terraform
- Migrate manual cluster configurations to **Terraform**.
- Use provider-specific modules to manage cloud-native Kubernetes (EKS/GKE/AKS) or local providers.
- Implement version-controlled infrastructure drift management.

### 2. Monitoring Refinement: Label Naming Strategy
- Standardize **Label Management** across Prometheus and Grafana.
- Implement custom tagging for environment-specific metrics (Prod vs Staging).
- Clean up metric naming conventions to improve dashboard readability and query speed.

### 3. Enterprise Logging: Transition to Logstash (JVM)
- Scale the infrastructure to support the full **Java-based Logstash implementation**.
- Transition from the lightweight Fluent Bit scraper to a complete Logstash indexing cluster.
- Leverage Logstash's advanced plugin library for complex data filtering and multi-destination routing.

### 4. Automated Cloud Backups
- Shift from local disk-based persistence to **Cloud Storage (AWS S3, Azure Blob, or GCP Storage)**.
- Implement automated snapshotting of PostgreSQL and GitLab data volumes.
- Configure cross-region redundancy for disaster recovery simulations.
