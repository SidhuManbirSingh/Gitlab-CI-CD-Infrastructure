#!/bin/bash
# ==============================================================================
# Script: bootstrap.sh
# Purpose: Spin up the entire Minikube GitLab CI/CD + Monitoring + EFK stack
#          from scratch in a single command.
# Usage:
#   ./scripts/bootstrap.sh [--with-logging] [--with-app]
# ==============================================================================

set -euo pipefail

WITH_LOGGING=false
WITH_APP=false

for arg in "$@"; do
  case "$arg" in
    --with-logging)
      WITH_LOGGING=true
      ;;
    --with-app)
      WITH_APP=true
      ;;
    --help|-h)
      echo "Usage: ./scripts/bootstrap.sh [--with-logging] [--with-app]"
      echo ""
      echo "Options:"
      echo "  --with-logging   Also deploy the EFK logging stack (Elasticsearch, Fluent Bit, Kibana) via Helm"
      echo "  --with-app       Also deploy the sample FastAPI microservice (app/k8s/deployment.yaml)"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg"
      echo "Run ./scripts/bootstrap.sh --help for usage."
      exit 1
      ;;
  esac
done

echo "=================================================="
echo "  GitLab CI/CD Infrastructure — Cluster Bootstrap"
echo "=================================================="

for cmd in minikube kubectl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: '$cmd' is not installed or not in PATH."
    exit 1
  fi
done

if [ "$WITH_LOGGING" = true ] && ! command -v helm >/dev/null 2>&1; then
  echo "Error: 'helm' is required when using --with-logging."
  exit 1
fi

# 1. Start Minikube with Calico CNI (required for NetworkPolicy enforcement)
if ! minikube status >/dev/null 2>&1; then
  echo "=> Starting Minikube (4 CPUs, 8192 MB RAM, Calico CNI)..."
  minikube start --driver=docker --cpus=4 --memory=8192 --cni=calico
else
  echo "=> Minikube is already running."
fi

# 2. Enable NGINX Ingress Controller
echo "=> Enabling ingress addon..."
minikube addons enable ingress

# 3. Initialize host directories & permissions
echo "=> Running scripts/init.sh..."
./scripts/init.sh

# 4. Ensure Kubernetes secrets exist
if [ ! -f k8s/base/secrets.yaml ]; then
  echo "=> k8s/base/secrets.yaml not found; copying from secrets.yaml.example..."
  cp k8s/base/secrets.yaml.example k8s/base/secrets.yaml
  echo "   WARNING: Update placeholder passwords in k8s/base/secrets.yaml for non-dev use!"
fi

# 5. Install cert-manager if not already installed
if ! kubectl get namespace cert-manager >/dev/null 2>&1; then
  echo "=> Installing cert-manager v1.16.2..."
  kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.16.2/cert-manager.yaml
  echo "=> Waiting for cert-manager webhook to become ready..."
  kubectl -n cert-manager wait --for=condition=available deployment/cert-manager-webhook --timeout=180s
else
  echo "=> cert-manager is already installed."
fi

# 6. Apply base Kubernetes stack via Kustomize
echo "=> Applying k8s/base/ manifests via Kustomize..."
kubectl apply -k k8s/base/

# 7. Optional: Deploy EFK Logging Stack
if [ "$WITH_LOGGING" = true ]; then
  echo "=> Deploying EFK Logging Stack in 'logging' namespace..."
  kubectl create namespace logging --dry-run=client -o yaml | kubectl apply -f -

  helm repo add elastic https://helm.elastic.co >/dev/null 2>&1 || true
  helm repo add fluent https://fluent.github.io/helm-charts >/dev/null 2>&1 || true
  helm repo update

  helm upgrade --install elasticsearch elastic/elasticsearch \
    -n logging -f k8s/logging/es-values.yaml

  kubectl -n logging create secret generic kibana-kibana-es-token \
    --from-literal=token=dummy-token \
    --dry-run=client -o yaml | kubectl apply -f -

  helm upgrade --install kibana elastic/kibana \
    -n logging -f k8s/logging/kibana-values.yaml

  helm upgrade --install fluent-bit fluent/fluent-bit \
    -n logging -f k8s/logging/fluent-bit-values.yaml
fi

# 8. Optional: Deploy Sample FastAPI Microservice
if [ "$WITH_APP" = true ]; then
  echo "=> Deploying sample-api microservice..."
  kubectl apply -f app/k8s/deployment.yaml
fi

echo ""
echo "=================================================="
echo "  Bootstrap Complete!"
echo "=================================================="
kubectl -n gitlab get pods,svc,ingress,networkpolicy
echo ""
echo "Next step: Run ./scripts/deploy-k8s.sh to open localhost port-forwards"
echo "for GitLab (8080), Grafana (3000), Prometheus (9090), and Kibana (5601)."
