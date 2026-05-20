# EKS GitOps Platform — Production Refactor Design

**Date:** 2026-05-17
**Status:** Approved

---

## Summary

Full production-grade refactor of the EKS GitOps Platform. Replaces Komodor with Datadog (full-stack observability), wires Flux GitOps to a parameterized GitHub repo, provisions remote Terraform state via S3 + DynamoDB, adds a real GitHub Actions CI/CD pipeline, fixes all current bugs and structural debt, and makes the repo forkable and runnable by anyone.

Single environment, production-grade.

---

## 1. Repository Structure

```
eks-gitops-platform/
├── bootstrap/                        # Run once — provisions S3 + DynamoDB for remote state
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
├── modules/
│   ├── cert_manager/                 # Improved: add variables.tf + outputs.tf
│   ├── datadog/                      # New: replaces komodor/
│   ├── flux/                         # Improved: add GitRepository + Kustomization wiring
│   ├── istio/                        # Improved: add variables.tf + outputs.tf
│   ├── postgres/                     # Improved: add variables.tf + outputs.tf
│   └── vault/                        # Fixed: correct manifest paths
├── flux-kustomize/test-app/          # Unchanged
├── manifests/                        # Unchanged
├── scripts/
│   ├── bootstrap.sh                  # New: runs bootstrap/ then writes backend.tf
│   └── one-shot-deploy.sh            # Fixed: correct paths, idempotent
├── .github/workflows/
│   ├── terraform-plan.yml            # New: runs on PR
│   └── terraform-apply.yml           # New: runs on merge to main
├── backend.tf                        # New: S3 remote state config
├── main.tf                           # Cleaned: remove duplicate vars, wire all modules
├── variables.tf                      # Cleaned: single source of truth
├── outputs.tf                        # Unchanged
├── providers.tf                      # New: explicit provider versions + IRSA
└── terraform.tfvars.example          # New: documents all required inputs
```

`komodor/` is removed entirely. `bootstrap/` is a one-time run with local state before the main root module is initialized.

---

## 2. State Management & Providers

### Bootstrap Module (`bootstrap/`)

Standalone Terraform root with its own local state (intentional — it bootstraps the remote state for everything else). Provisions:

- **S3 bucket** — versioning enabled, SSE-S3 encryption, public access fully blocked
- **DynamoDB table** — `LockID` hash key for state locking

`scripts/bootstrap.sh` runs `bootstrap/` and writes the resulting bucket name and table name into `backend.tf` automatically — no manual copy-paste.

### `backend.tf`

```hcl
terraform {
  backend "s3" {
    bucket         = "<generated-by-bootstrap>"
    key            = "eks-gitops-platform/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "<generated-by-bootstrap>"
    encrypt        = true
  }
}
```

### `providers.tf`

Explicit version constraints for all providers:

```hcl
terraform {
  required_providers {
    aws        = { source = "hashicorp/aws",        version = "~> 5.0" }
    helm       = { source = "hashicorp/helm",       version = "~> 2.13" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 2.29" }
  }
}
```

IRSA configured via the `aws` provider and `eks` data sources — enables Datadog, cert-manager, and Vault to assume IAM roles without static credentials.

---

## 3. Datadog Module (`modules/datadog/`)

Replaces `modules/komodor/` entirely. Installs the Datadog Agent via the official `datadog/datadog` Helm chart.

### What gets deployed

| Component | Purpose |
|---|---|
| DaemonSet Agent | Node-level metrics, host network stats |
| Cluster Agent | Kubernetes state metrics (deployments, pods, nodes, HPA) |
| APM | Trace collection, port 8126 on all nodes |
| Log Collection | All container logs with Kubernetes metadata tagging |
| NPM | Off by default, enabled via variable |

### Module inputs (`variables.tf`)

| Variable | Type | Default | Notes |
|---|---|---|---|
| `datadog_api_key` | string | — | Sensitive, required |
| `datadog_app_key` | string | — | Sensitive, required |
| `datadog_site` | string | `"datadoghq.com"` | Override for EU: `datadoghq.eu` |
| `cluster_name` | string | — | Passed from root, tags all telemetry |
| `enable_npm` | bool | `false` | Network Performance Monitoring |

### IRSA

Datadog agent gets an IAM role with read-only EC2/EKS permissions to enrich metrics with AWS metadata (instance type, AZ, etc.) without static credentials.

---

## 4. Flux GitOps Wiring (`modules/flux/`)

### Current problem

The Flux module installs the controller but never creates a `GitRepository` or `Kustomization` — GitOps is not active.

### Fix

The module creates two additional `kubernetes_manifest` resources:

1. **`GitRepository`** — points at the user's GitHub repo, watches the configured branch, polls every 1 minute
2. **`Kustomization`** — syncs `flux-kustomize/` path from that repo, health checks enabled, pruning enabled (orphaned resources deleted automatically)

### Module inputs added

| Variable | Default | Notes |
|---|---|---|
| `github_repo_url` | — | Required. e.g. `https://github.com/yourname/eks-gitops-platform` |
| `github_branch` | `"main"` | Branch to watch |
| `flux_sync_path` | `"./flux-kustomize"` | Path within repo to sync |

### Authentication

Public repos require no credentials. A commented-out `flux_secret` resource block is included for private repos (GitHub PAT in a Kubernetes secret), clearly documented in `terraform.tfvars.example`.

### Result

Anyone who forks the repo sets `github_repo_url` in their tfvars and Flux immediately syncs their fork. The `test-app` in `flux-kustomize/test-app/` deploys automatically as a GitOps smoke test.

---

## 5. GitHub Actions CI/CD Pipeline

### `terraform-plan.yml` — triggers on Pull Request

1. Checkout + setup Terraform
2. `terraform fmt -check` — fails PR if formatting is off
3. `terraform validate`
4. `tfsec` — static security scan, fails on HIGH/CRITICAL findings
5. `terraform plan` — output posted as PR comment via `actions/github-script`

### `terraform-apply.yml` — triggers on push to `main`

1. Checkout + setup Terraform
2. `terraform init` with S3 backend
3. `terraform plan` — re-runs plan to ensure state is current at apply time
4. `terraform apply -auto-approve`

### GitHub Secrets required

| Secret | Purpose |
|---|---|
| `AWS_ACCESS_KEY_ID` | Terraform AWS access |
| `AWS_SECRET_ACCESS_KEY` | Terraform AWS access |
| `DATADOG_API_KEY` | Passed as `TF_VAR_datadog_api_key` |
| `DATADOG_APP_KEY` | Passed as `TF_VAR_datadog_app_key` |
| `TF_VAR_github_repo_url` | Flux GitRepository target |

### Concurrency & ordering

- Apply workflow requires plan workflow to pass (`needs:` dependency)
- `concurrency: group: terraform` prevents simultaneous applies corrupting state

---

## 6. Fixes & Cleanup

### Structural fixes

| Issue | Fix |
|---|---|
| Variables duplicated between `main.tf` and `variables.tf` | Remove duplicates from `main.tf`; `variables.tf` is sole source of truth |
| `cluster_version = "1.29"` hardcoded | Promoted to variable, default `"1.30"` |
| Modules lack `variables.tf` / `outputs.tf` | Added to all modules |
| Vault manifest path incorrect | Files moved to `modules/vault/` to match `${path.module}/` references |
| VPC block ignores `var.vpc_cidr` etc. | Updated to use all variables from `variables.tf` |
| Inline `provider "aws"` in `main.tf` | Moved to `providers.tf` |

### `one-shot-deploy.sh` rewrite

- Paths corrected to `modules/` subdirectory structure
- Bootstrap step added at top
- References to non-existent `app-deploy.yaml` removed (Flux wiring handled by Terraform)
- Idempotent checks added

### `terraform.tfvars.example`

Documents every required and optional variable with descriptions and example values. Sensitive variables (API keys) clearly marked with instructions never to commit actual values.

---

## 7. Onboarding Flow (for anyone who forks)

```
1. Clone the repo
2. Configure AWS credentials (AWS_PROFILE or env vars)
3. Copy terraform.tfvars.example → terraform.tfvars and fill in values
4. Run: bash scripts/bootstrap.sh   # creates S3 + DynamoDB, writes backend.tf
5. Run: terraform init               # initializes with remote state
6. Run: terraform apply              # provisions EKS + all platform services
# OR: push to GitHub and let Actions handle apply
```

---

## 8. What Is Not Changing

- `flux-kustomize/test-app/` manifests — unchanged
- `manifests/cert-manager/`, `manifests/istio/`, `manifests/vault/` — unchanged
- `outputs.tf` — unchanged
- Overall EKS cluster topology (VPC CIDR, subnet layout, node group sizing)
- Istio, cert-manager, Postgres, Vault Helm chart versions (bumped only if a newer stable version exists)
