#!/bin/bash
# bootstrap.sh — idempotent k3s + Helm installer
# Mirrors terraform/loki-bootstrap/bootstrap.sh pattern
# Runs on: Docker container (local dev) or EC2 instance (prod)
set -euo pipefail

LOG=/var/log/tempo-bootstrap.log
exec > >(tee -a "$LOG") 2>&1

echo "[$(date)] === bootstrap.sh start ==="

# ── 1. k3s ──────────────────────────────────────────────────────────────────
if command -v k3s &>/dev/null && k3s kubectl get nodes &>/dev/null 2>&1; then
  echo "[$(date)] k3s already installed and running — skipping"
else
  echo "[$(date)] Installing k3s..."
  curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --disable traefik --write-kubeconfig-mode=644" sh -

  # Wait for k3s to be ready (up to 120s)
  echo "[$(date)] Waiting for k3s node to be Ready..."
  for i in $(seq 1 24); do
    if k3s kubectl get nodes 2>/dev/null | grep -q " Ready"; then
      echo "[$(date)] k3s node is Ready"
      break
    fi
    echo "[$(date)] Attempt $i/24 — not ready yet, waiting 5s..."
    sleep 5
  done
fi

# ── 2. Helm ──────────────────────────────────────────────────────────────────
if command -v helm &>/dev/null; then
  echo "[$(date)] Helm already installed — skipping"
else
  echo "[$(date)] Installing Helm..."
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
fi

# ── 3. Helm repos ────────────────────────────────────────────────────────────
echo "[$(date)] Adding Helm repos..."
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
helm repo add grafana   https://grafana.github.io/helm-charts  2>/dev/null || true
helm repo add bitnami   https://charts.bitnami.com/bitnami      2>/dev/null || true
helm repo update

# ── 4. Namespaces ─────────────────────────────────────────────────────────────
echo "[$(date)] Creating namespaces..."
k3s kubectl create namespace tempo   --dry-run=client -o yaml | k3s kubectl apply -f -
k3s kubectl create namespace minio   --dry-run=client -o yaml | k3s kubectl apply -f -

echo "[$(date)] === bootstrap.sh complete ==="
