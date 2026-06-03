# ev-grafana-dev-stack

Observability dev stack: Grafana Tempo (simple scalable) + MinIO running in k3s, managed by ArgoCD (App of Apps pattern).
The same Terraform bootstrap works for both local Docker and a real EC2 instance — only `terraform.tfvars` changes.

---

## Infrastructure Architecture

### Multi-cluster overview

ArgoCD lives on **ev-dev** and manages **4 registered clusters**. All `Application` CRDs (root-app + child apps) are created on ev-dev. The apps are then deployed to their respective destination clusters.

```
GitHub repo: Beep-Technologies/ev-infrastructure (branch: pa-dev-uat)
  └── observability/dev/ev-grafana-dev-stack/argocd/   ← GitOps source
        ├── root-app.yaml        (App of Apps — lives on ev-dev)
        ├── minio-app.yaml       (child app → dest: observability cluster)
        └── tempo-app.yaml       (child app → dest: observability cluster)

                    ↓ ArgoCD syncs from repo
┌──────────────────────────────────────────────────────────────────────────┐
│  EC2: ev-dev (10.0.0.138)  — ArgoCD CONTROL PLANE                       │
│  SSH: ec2-user  via ProxyJump ev-dev-nat (122.248.231.247)               │
│                                                                          │
│  ┌─────────────────────────────────────────────────────────────────┐    │
│  │  Docker Compose Stack  (ArgoCD server)                          │    │
│  │   argocd-server          :8080/:8443                            │    │
│  │   argocd-repo-server                                            │    │
│  │   argocd-application-controller                                 │    │
│  │   argocd-dex-server                                             │    │
│  │   argocd-redis                                                  │    │
│  │   argocd-cli             (helper container for CLI ops)         │    │
│  │                                                                 │    │
│  │   Public URL: https://argocd-uat.beepbeep.tech                 │    │
│  └──────────────────────┬──────────────────────────────────────────┘    │
│                         │  All Application CRDs stored here             │
│  k3s (ev-dev cluster)  ← namespace: argocd                              │
│    root-app (App of Apps) — watches repo path above                     │
│      ├── minio-app    (destination → observability cluster)             │
│      └── tempo-app    (destination → observability cluster)             │
└──────────────────────────────────────────────────────────────────────────┘
         │ manages via registered kubeconfig
         ├──────────────────────────────────────────────────────────────────┐
         │  CLUSTER 1: ev-dev  (k3s, multi-node EC2)                         │
         │  API: https://122.248.231.247:6443  (NAT IP)  v1.29               │
         │  Apps: EV dev platform services                                   │
         └──────────────────────────────────────────────────────────────────┘
         ├──────────────────────────────────────────────────────────────────┐
         │  CLUSTER 2: ev-uat  (EKS, ap-southeast-1)                        │
         │  API: https://28A0558DA68AB8ED05033615ABC182D7.gr7               │
         │            .ap-southeast-1.eks.amazonaws.com  v1.34              │
         │  Apps: EV UAT platform services                                   │
         └──────────────────────────────────────────────────────────────────┘
         ├──────────────────────────────────────────────────────────────────┐
         │  CLUSTER 3: in-cluster  (ArgoCD Docker host itself)              │
         │  API: https://kubernetes.default.svc  — status: Unknown          │
         └──────────────────────────────────────────────────────────────────┘
         └──────────────────────────────────────────────────────────────────┐
            CLUSTER 4: observability-dev  (k3s single-node, ev-grafana)    │
            API: https://10.0.0.52:6443  v1.35                              │
            EC2: ev-grafana  via ProxyJump ev-dev-nat                       │
            kubeconfig: /etc/rancher/k3s/k3s.yaml  (sudo required)         │
                                                                            │
            namespace: observability                                        │
              ├── minio   (S3 backend for Tempo)                           │
              └── tempo   (tempo-distributed Helm chart)                   │
                   ├── distributor   OTLP gRPC :4317 / HTTP :4318          │
                   ├── ingester                                             │
                   ├── querier                                              │
                   ├── query-frontend  :3200                               │
                   └── compactor                                            │
            └──────────────────────────────────────────────────────────────┘
```

### Registered clusters in ArgoCD

| Name | Server URL | Version | Status | Notes |
|---|---|---|---|---|
| `ev-dev` | `https://122.248.231.247:6443` | 1.29 | Successful | k3s multi-node, accessed via NAT IP |
| `ev-uat` | `https://28A0558DA68AB8ED05033615ABC182D7.gr7.ap-southeast-1.eks.amazonaws.com` | 1.34 | Successful | EKS, ap-southeast-1 |
| `in-cluster` | `https://kubernetes.default.svc` | — | Unknown | ArgoCD Docker host itself |
| `observability-dev` | `https://10.0.0.52:6443` | 1.35 | Successful | k3s single-node on ev-grafana |

> **Rule:** All `Application` CRD objects are **always created on ev-dev** (the ArgoCD control cluster). The `spec.destination.server` field controls which cluster the app is *deployed to*.

### Key design decisions

| Concern | Decision |
|---|---|
| ArgoCD control plane | Docker Compose on ev-dev EC2 (not inside k3s) |
| Application CRDs | Always on ev-dev (`namespace: argocd`) |
| Observability workloads | Deployed to observability cluster (ev-grafana k3s) |
| ArgoCD→observability | Via host IP `https://10.0.0.52:6443` (registered kubeconfig) |
| GitOps pattern | App of Apps — root-app on ev-dev creates child apps from repo |
| Storage backend | MinIO in-cluster on observability (no external S3 in dev) |
| SSH access | Both ev-dev and ev-grafana via ProxyJump `ev-dev-nat` |

---

## Operations Reference

### SSH access

```bash
# ArgoCD control plane (where Application CRDs live)
ssh ev-dev

# Observability workload cluster (where Tempo/MinIO run)
ssh ev-grafana
```

Your `~/.ssh/config` entries:
```
Host ev-dev-nat           # NAT bastion / jump host
    HostName 122.248.231.247
    User ec2-user
    IdentityFile ~/.ssh/voltality_rsa

Host ev-dev               # ArgoCD control plane (10.0.0.138)
    User ec2-user
    HostName 10.0.0.138
    IdentityFile ~/.ssh/voltality_rsa
    ProxyJump ev-dev-nat

Host ev-grafana           # Observability k3s cluster (10.0.0.52)
    User ec2-user
    HostName 10.0.0.52
    IdentityFile ~/.ssh/voltality_rsa
    ProxyJump ev-dev-nat
```

---

### kubectl on k3s (run from your local machine)

#### ev-dev — ArgoCD control cluster (Application CRDs live here)

```bash
# All ArgoCD Application CRDs are on ev-dev
ssh ev-dev "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml -n argocd get applications"

# Describe a specific application
ssh ev-dev "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml -n argocd describe application tempo"

# Remove a stuck finalizer (force-delete a stuck "Deleting" app)
ssh ev-dev "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml \
  -n argocd patch application <app-name> \
  --type json \
  -p '[{\"op\":\"remove\",\"path\":\"/metadata/finalizers\"}]'"

# All pods on ev-dev
ssh ev-dev "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get pods -A"
```

#### ev-grafana — Observability workload cluster (Tempo + MinIO run here)

The k3s kubeconfig is at `/etc/rancher/k3s/k3s.yaml` on the EC2 and requires `sudo`.

**General pattern:**
```bash
ssh ev-grafana "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml <args>"
```

**Common commands:**

```bash
# All pods
ssh ev-grafana "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get pods -A"

# Pods in observability namespace
ssh ev-grafana "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get pods -n observability"

# Get all namespaces
ssh ev-grafana "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get namespaces"

# Check node status
ssh ev-grafana "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml get nodes"

# Tail tempo-distributor logs
ssh ev-grafana "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml logs \
  -n observability -l app.kubernetes.io/name=tempo-distributor --tail=50"
```

**Copy kubeconfig locally** (for direct `kubectl` without SSH):
```bash
ssh ev-grafana "sudo cat /etc/rancher/k3s/k3s.yaml" \
  | sed 's|https://127.0.0.1:6443|https://10.0.0.52:6443|g' \
  > ~/.kube/config-ev-grafana

kubectl --kubeconfig ~/.kube/config-ev-grafana get pods -A
```

---

### ArgoCD — Docker Compose stack

ArgoCD runs as a Docker Compose stack on the EC2 (not inside k3s).

**Access the ArgoCD UI:**
- URL: **https://argocd-uat.beepbeep.tech**

**Access via CLI through the argocd-cli container:**

```bash
# Login
ssh ev-grafana 'docker exec argocd-cli \
  argocd login argocd-server:8080 --username admin --password "<password>" --insecure'

# List all applications
ssh ev-grafana 'docker exec argocd-cli argocd app list'

# Sync an application
ssh ev-grafana 'docker exec argocd-cli argocd app sync tempo'

# Get application status
ssh ev-grafana 'docker exec argocd-cli argocd app get tempo'

# List registered clusters
ssh ev-grafana 'docker exec argocd-cli argocd cluster list'
```

**Docker Compose operations:**
```bash
# Check ArgoCD container status
ssh ev-grafana 'docker ps --filter name=argocd'

# View ArgoCD server logs
ssh ev-grafana 'docker logs argocd-server --tail 50'

# Restart ArgoCD stack
ssh ev-grafana 'cd ~/argocd && docker-compose restart'
```

---

### Fix stuck "Deleting" ArgoCD Application

Application CRDs live on **ev-dev** k3s (`namespace: argocd`). Run these against ev-dev:

```bash
# Remove the finalizer to force-delete
ssh ev-dev "sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml \
  -n argocd patch application <app-name> \
  --type json \
  -p '[{\"op\":\"remove\",\"path\":\"/metadata/finalizers\"}]'"
```

Or edit interactively on ev-dev:
```bash
ssh ev-dev
sudo kubectl --kubeconfig /etc/rancher/k3s/k3s.yaml -n argocd edit application <app-name>
# Remove the finalizers: section, save and exit
```

---

### Apply / upsert ArgoCD Application manifests

```bash
# Apply root-app (upsert — safe to re-run)
cat argocd/root-app.yaml | ssh ev-grafana \
  'docker exec -i argocd-cli argocd app create -f - --upsert'

# Apply child apps
cat argocd/minio-app.yaml | ssh ev-grafana \
  'docker exec -i argocd-cli argocd app create -f - --upsert'

cat argocd/tempo-app.yaml | ssh ev-grafana \
  'docker exec -i argocd-cli argocd app create -f - --upsert'

# Sync all apps
ssh ev-grafana 'docker exec argocd-cli argocd app sync --all'
```

---

## Terraform Bootstrap (one-time setup — local Docker dev only)

### Prerequisites

- Docker + Docker Compose
- Terraform ≥ 1.5
- `ssh`, `scp` available locally (used by Terraform `local-exec`)
- `kubectl` + `helm` (optional, for manual inspection)

## Quick Start — Local Dev

### 1. Generate SSH keypair (once)

```bash
cd local-tempo-k3s
ssh-keygen -t ed25519 -f ssh_keys/id_ed25519 -N ""
```

### 2. Start the Docker SSH server

```bash
export SSH_PUBLIC_KEY="$(cat ssh_keys/id_ed25519.pub)"
docker-compose up -d --build
```

Verify SSH works:

```bash
ssh -i ssh_keys/id_ed25519 -p 2222 -o StrictHostKeyChecking=no k3s-user@127.0.0.1
```

### 3. Run Terraform

```bash
cd terraform
cp terraform.tfvars.local.example terraform.tfvars
terraform init
terraform apply
```

Terraform will:
1. Copy and run `scripts/bootstrap.sh` on the container (installs k3s + Helm)
2. Pull the kubeconfig to `~/.kube/config-tempo`
3. Deploy MinIO (in-cluster S3 backend)
4. Deploy Tempo simple scalable via `grafana/tempo-distributed` Helm chart

### 4. Verify

```bash
# All pods running?
kubectl --kubeconfig ~/.kube/config-tempo get pods -A

# Send a test trace (OTLP gRPC)
kubectl --kubeconfig ~/.kube/config-tempo \
  port-forward svc/tempo-distributor 4317:4317 -n tempo &

# Query Tempo
kubectl --kubeconfig ~/.kube/config-tempo \
  port-forward svc/tempo-query-frontend 3200:3200 -n tempo &
curl http://localhost:3200/ready
```

## Switching to Real EC2

```bash
cd terraform
cp terraform.tfvars.ec2.example terraform.tfvars
# Edit terraform.tfvars — set server_ip, ssh_private_key_path, bastion if needed
terraform init
terraform apply
```

No code changes needed. The same `main.tf` handles both local and EC2.

## Register k3s Cluster in ArgoCD (External Docker Stack)

ArgoCD runs as a Docker Compose stack on the same EC2 — not inside k3s. The cluster must be registered manually using the `argocd-cli` container.

### 1. Copy k3s kubeconfig into the argocd-cli container

```bash
# Copy kubeconfig from k3s node into the argocd-cli container
ssh ev-grafana 'sudo cat /etc/rancher/k3s/k3s.yaml' | \
  ssh ev-grafana 'cat > /tmp/k3s.yaml'

ssh ev-grafana 'docker cp /tmp/k3s.yaml argocd-cli:/tmp/k3s.yaml'
```

### 2. Fix the server URL (127.0.0.1 → 10.0.0.52)

ArgoCD Docker containers reach the k3s API via the host IP, not `127.0.0.1`:

```bash
ssh ev-grafana 'docker exec argocd-cli \
  sed -i "s|https://127.0.0.1:6443|https://10.0.0.52:6443|g" /tmp/k3s.yaml'
```

### 3. Login to ArgoCD

```bash
ssh ev-grafana 'docker exec argocd-cli \
  argocd login argocd-server:8080 \
    --username admin \
    --password "xxxx" \
    --insecure'
```

### 4. Add the cluster

```bash
ssh ev-grafana 'docker exec argocd-cli \
  argocd cluster add default \
    --name observability-dev \
    --kubeconfig /tmp/k3s.yaml \
    --insecure \
    --yes'
```

Verify:

```bash
ssh ev-grafana 'docker exec argocd-cli argocd cluster list'
```

Expected output:
```
SERVER                          NAME               VERSION  STATUS
https://10.0.0.52:6443          observability-dev  1.x      Successful
```

### 5. Apply ArgoCD Application manifests

```bash
# From your local machine (inside local-tempo-k3s/)
cat argocd/test-guestbook-app.yaml | ssh ev-grafana \
  'docker exec -i argocd-cli argocd app create -f -'

cat argocd/minio-app.yaml | ssh ev-grafana \
  'docker exec -i argocd-cli argocd app create -f -'

cat argocd/tempo-app.yaml | ssh ev-grafana \
  'docker exec -i argocd-cli argocd app create -f -'
```

Or sync after creation:

```bash
ssh ev-grafana 'docker exec argocd-cli argocd app sync test-guestbook'
ssh ev-grafana 'docker exec argocd-cli argocd app list'
```

> **Note:** All Application manifests targeting the observability cluster must use `destination.server: https://10.0.0.52:6443` — the registered kubeconfig URL for that cluster.

---

## File Reference

```
local-tempo-k3s/
├── docker/
│   └── Dockerfile                        debian:12 + openssh-server, accepts SSH_PUBLIC_KEY arg
├── docker-compose.yml                    privileged container, ports 2222/6443/4317/4318/3200
├── scripts/
│   └── bootstrap.sh                      idempotent: k3s install → Helm install → repos → namespaces
├── ssh_keys/                             gitignored — generate id_ed25519 here
└── terraform/
    ├── main.tf                           4-step deploy: bootstrap → kubeconfig → minio → tempo
    ├── variables.tf                      all inputs with defaults
    ├── outputs.tf                        endpoints + kubectl command
    ├── helm-values/
    │   ├── minio.yaml                    standalone MinIO, bucket "tempo", ClusterIP
    │   └── tempo.yaml                    simple scalable, S3 backend → MinIO, NodePort endpoints
    ├── terraform.tfvars.local.example    copy → terraform.tfvars for local dev
    └── terraform.tfvars.ec2.example      copy → terraform.tfvars for EC2 prod
```

## Tempo Endpoints (after deploy)

| Endpoint | Port | Protocol | Usage |
|---|---|---|---|
| OTLP gRPC | 4317 | gRPC | Send traces from apps |
| OTLP HTTP | 4318 | HTTP | Send traces from apps |
| Query HTTP | 3200 | HTTP | Grafana datasource URL |

## Grafana Datasource

Add a **Tempo** datasource in Grafana with:
- URL: `http://<server_ip>:3200`  (or `http://localhost:3200` after port-forward)

## Tear Down

```bash
# Terraform resources
cd terraform && terraform destroy

# Docker container
cd .. && docker-compose down -v
```

## Force Re-bootstrap

If you need Terraform to re-run `bootstrap.sh` on an existing server:

```bash
# In terraform.tfvars, set:
force_bootstrap = "2026-05-28"
terraform apply
```

## Notes

- k3s runs **without systemd** inside the container — this is normal; it self-supervises.
- MinIO credentials (`tempo-admin` / `tempo-secret-change-me`) are for local dev only — change them for EC2.
- The kubeconfig is written to `~/.kube/config-tempo` to avoid overwriting your default kubeconfig.
