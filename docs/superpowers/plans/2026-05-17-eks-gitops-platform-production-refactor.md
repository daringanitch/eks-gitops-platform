# EKS GitOps Platform — Production Refactor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refactor the EKS GitOps Platform into a production-grade, forkable Terraform monorepo with remote state, full Datadog observability, active Flux GitOps, and a real GitHub Actions CI/CD pipeline.

**Architecture:** A single Terraform root (`eks-gitops-platform/main.tf`) calls all child modules in `modules/`. A separate `bootstrap/` root (local state only) provisions the S3 + DynamoDB backend before the main root is initialized. The `providers.tf` configures AWS, Helm, and Kubernetes providers using EKS cluster outputs. Komodor is removed; Datadog replaces it with full APM + logs + metrics via IRSA.

**Tech Stack:** Terraform ≥ 1.7, AWS provider ~> 5.0, Helm provider ~> 2.13, Kubernetes provider ~> 2.29, terraform-aws-modules/vpc v5.8.1, terraform-aws-modules/eks v20.8.4, Datadog Helm chart v3.67.0, fluxcd-community/flux2 v2.10.0, GitHub Actions.

---

## File Map

All paths below are relative to the Terraform root: `eks-gitops-platform/eks-gitops-platform/`

| Action | File | Purpose |
|---|---|---|
| Create | `bootstrap/main.tf` | S3 bucket + DynamoDB table for remote state |
| Create | `bootstrap/variables.tf` | Bootstrap inputs |
| Create | `bootstrap/outputs.tf` | Bucket + table name outputs |
| Create | `providers.tf` | All provider version constraints + Helm/K8s config |
| Create | `backend.tf` | S3 backend stub (overwritten by bootstrap.sh) |
| Rewrite | `variables.tf` | Single source of truth — add cluster_version, datadog, flux vars |
| Rewrite | `main.tf` | Remove duplicate vars + inline provider; fix EKS args; wire all modules |
| Create | `modules/cert_manager/variables.tf` | Namespace + chart version inputs |
| Create | `modules/cert_manager/outputs.tf` | Separate outputs file |
| Create | `modules/istio/variables.tf` | Namespace + chart version inputs |
| Create | `modules/istio/outputs.tf` | Separate outputs file |
| Create | `modules/postgres/variables.tf` | Namespace + chart version inputs |
| Create | `modules/postgres/outputs.tf` | Separate outputs file |
| Rewrite | `modules/vault/main.tf` | Replace broken kubernetes_manifest with native k8s resources |
| Create | `modules/vault/variables.tf` | Namespace + chart version inputs |
| Create | `modules/vault/outputs.tf` | Separate outputs file |
| Rewrite | `modules/flux/main.tf` | Add GitRepository + Kustomization resources |
| Create | `modules/flux/variables.tf` | github_repo_url, github_branch, flux_sync_path |
| Create | `modules/flux/outputs.tf` | Separate outputs file |
| Create | `modules/datadog/main.tf` | Datadog Helm release + IRSA IAM role |
| Create | `modules/datadog/variables.tf` | API keys, site, cluster_name, OIDC inputs |
| Create | `modules/datadog/outputs.tf` | Namespace + IAM role ARN |
| Create | `modules/datadog/values.yaml` | Datadog Helm values (APM, logs, cluster agent) |
| Delete | `modules/komodor/` | Entire directory removed |
| Rewrite | `scripts/bootstrap.sh` | Runs bootstrap/, writes backend.tf |
| Rewrite | `scripts/one-shot-deploy.sh` | Fixed paths, idempotent, single root apply |
| Create | `.github/workflows/terraform-plan.yml` | PR: fmt + validate + tfsec + plan + comment |
| Create | `.github/workflows/terraform-apply.yml` | Push to main: plan + apply |
| Create | `terraform.tfvars.example` | Documents all required inputs |
| Update | `.gitignore` | Add terraform.tfvars, *.tfstate, terraform.lock.hcl to ignore |
| Update | `README.md` | New onboarding flow + GitHub Secrets table |

---

## Task 1: Bootstrap Module — S3 + DynamoDB State Backend

**Files:**
- Create: `eks-gitops-platform/bootstrap/main.tf`
- Create: `eks-gitops-platform/bootstrap/variables.tf`
- Create: `eks-gitops-platform/bootstrap/outputs.tf`

- [ ] **Step 1: Create `bootstrap/main.tf`**

```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  required_version = ">= 1.7"
}

provider "aws" {
  region = var.aws_region
}

resource "aws_s3_bucket" "tfstate" {
  bucket = var.state_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_dynamodb_table" "tfstate_lock" {
  name         = var.lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}
```

- [ ] **Step 2: Create `bootstrap/variables.tf`**

```hcl
variable "aws_region" {
  description = "AWS region for state infrastructure"
  type        = string
  default     = "us-west-2"
}

variable "state_bucket_name" {
  description = "S3 bucket name for Terraform state — must be globally unique"
  type        = string
  default     = "eks-gitops-tfstate"
}

variable "lock_table_name" {
  description = "DynamoDB table name for state locking"
  type        = string
  default     = "eks-gitops-tfstate-lock"
}
```

- [ ] **Step 3: Create `bootstrap/outputs.tf`**

```hcl
output "state_bucket_name" {
  description = "S3 bucket name for Terraform state"
  value       = aws_s3_bucket.tfstate.bucket
}

output "lock_table_name" {
  description = "DynamoDB table name for state locking"
  value       = aws_dynamodb_table.tfstate_lock.name
}

output "aws_region" {
  description = "AWS region where state infrastructure was created"
  value       = var.aws_region
}
```

- [ ] **Step 4: Validate the bootstrap module**

```bash
cd eks-gitops-platform/eks-gitops-platform/bootstrap
terraform init -input=false
terraform validate
terraform fmt -check
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit**

```bash
git add eks-gitops-platform/bootstrap/
git commit -m "feat: add bootstrap module for S3 + DynamoDB remote state"
```

---

## Task 2: providers.tf and backend.tf

**Files:**
- Create: `eks-gitops-platform/providers.tf`
- Create: `eks-gitops-platform/backend.tf`

- [ ] **Step 1: Create `providers.tf`**

```hcl
terraform {
  required_version = ">= 1.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.aws_region]
    }
  }
}

provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name, "--region", var.aws_region]
  }
}
```

- [ ] **Step 2: Create `backend.tf`**

```hcl
# Generated by scripts/bootstrap.sh — do not edit manually.
# Run scripts/bootstrap.sh to populate the bucket and table names.
terraform {
  backend "s3" {
    bucket         = "REPLACE_WITH_BUCKET_NAME"
    key            = "eks-gitops-platform/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "REPLACE_WITH_TABLE_NAME"
    encrypt        = true
  }
}
```

- [ ] **Step 3: Commit**

```bash
git add eks-gitops-platform/providers.tf eks-gitops-platform/backend.tf
git commit -m "feat: add providers.tf with version constraints and Helm/K8s config"
```

---

## Task 3: Rewrite variables.tf — Single Source of Truth

**Files:**
- Rewrite: `eks-gitops-platform/variables.tf`

- [ ] **Step 1: Overwrite `variables.tf` with complete variable set**

```hcl
variable "aws_region" {
  description = "AWS region to deploy all resources"
  type        = string
  default     = "us-west-2"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "eks-gitops-cluster"
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.30"
}

variable "environment" {
  description = "Environment tag applied to all resources"
  type        = string
  default     = "prod"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "private_subnets" {
  description = "List of private subnet CIDRs"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
}

variable "public_subnets" {
  description = "List of public subnet CIDRs"
  type        = list(string)
  default     = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]
}

variable "datadog_api_key" {
  description = "Datadog API key — store in GitHub Secrets as DATADOG_API_KEY"
  type        = string
  sensitive   = true
}

variable "datadog_app_key" {
  description = "Datadog application key — store in GitHub Secrets as DATADOG_APP_KEY"
  type        = string
  sensitive   = true
}

variable "datadog_site" {
  description = "Datadog intake site (datadoghq.com for US, datadoghq.eu for EU)"
  type        = string
  default     = "datadoghq.com"
}

variable "enable_npm" {
  description = "Enable Datadog Network Performance Monitoring (requires kernel headers on nodes)"
  type        = bool
  default     = false
}

variable "github_repo_url" {
  description = "GitHub repo URL for Flux to sync — e.g. https://github.com/yourname/eks-gitops-platform"
  type        = string
}

variable "github_branch" {
  description = "Git branch Flux watches for changes"
  type        = string
  default     = "main"
}

variable "flux_sync_path" {
  description = "Path within the repo that Flux syncs to the cluster"
  type        = string
  default     = "./flux-kustomize"
}
```

- [ ] **Step 2: Commit**

```bash
git add eks-gitops-platform/variables.tf
git commit -m "refactor: variables.tf is now single source of truth; add cluster_version, datadog, flux vars"
```

---

## Task 4: Rewrite main.tf — Fix EKS Args and Wire All Modules

**Files:**
- Rewrite: `eks-gitops-platform/main.tf`

Note: The current `main.tf` has three bugs: (1) `subnets` should be `subnet_ids`, (2) `desired_capacity`/`max_capacity`/`min_capacity` should be `desired_size`/`max_size`/`min_size`, (3) inline `provider "aws"` and duplicate variable blocks must be removed.

- [ ] **Step 1: Overwrite `main.tf`**

```hcl
data "aws_availability_zones" "available" {}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "eks-vpc"
  cidr = var.vpc_cidr

  azs             = slice(data.aws_availability_zones.available.names, 0, 3)
  private_subnets = var.private_subnets
  public_subnets  = var.public_subnets

  enable_nat_gateway = true
  single_nat_gateway = true

  tags = {
    Terraform   = "true"
    Environment = var.environment
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "20.8.4"

  cluster_name                   = var.cluster_name
  cluster_version                = var.cluster_version
  subnet_ids                     = module.vpc.private_subnets
  vpc_id                         = module.vpc.vpc_id
  cluster_endpoint_public_access = true

  enable_irsa = true

  eks_managed_node_group_defaults = {
    instance_types = ["t3.medium"]
  }

  eks_managed_node_groups = {
    default = {
      desired_size   = 3
      max_size       = 4
      min_size       = 2
      instance_types = ["t3.medium"]
      capacity_type  = "ON_DEMAND"
    }
  }

  tags = {
    Environment = var.environment
    Terraform   = "true"
  }
}

module "cert_manager" {
  source = "./modules/cert_manager"

  depends_on = [module.eks]
}

module "istio" {
  source = "./modules/istio"

  depends_on = [module.eks]
}

module "vault" {
  source = "./modules/vault"

  depends_on = [module.eks]
}

module "postgres" {
  source = "./modules/postgres"

  depends_on = [module.eks]
}

module "flux" {
  source = "./modules/flux"

  github_repo_url = var.github_repo_url
  github_branch   = var.github_branch
  flux_sync_path  = var.flux_sync_path

  depends_on = [module.eks]
}

module "datadog" {
  source = "./modules/datadog"

  datadog_api_key   = var.datadog_api_key
  datadog_app_key   = var.datadog_app_key
  datadog_site      = var.datadog_site
  cluster_name      = var.cluster_name
  enable_npm        = var.enable_npm
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.cluster_oidc_issuer_url

  depends_on = [module.eks]
}
```

- [ ] **Step 2: Validate (skip backend check since backend.tf has placeholder)**

```bash
cd eks-gitops-platform/eks-gitops-platform
terraform init -backend=false -input=false
terraform validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add eks-gitops-platform/main.tf
git commit -m "fix: correct EKS arg names (subnet_ids, desired_size); wire all child modules; remove duplicate vars"
```

---

## Task 5: cert_manager Module — Add variables.tf and outputs.tf

**Files:**
- Create: `eks-gitops-platform/modules/cert_manager/variables.tf`
- Rewrite: `eks-gitops-platform/modules/cert_manager/outputs.tf` (currently inline in main.tf)
- Modify: `eks-gitops-platform/modules/cert_manager/main.tf`

- [ ] **Step 1: Create `modules/cert_manager/variables.tf`**

```hcl
variable "namespace" {
  description = "Namespace for cert-manager"
  type        = string
  default     = "cert-manager"
}

variable "chart_version" {
  description = "cert-manager Helm chart version"
  type        = string
  default     = "v1.14.3"
}
```

- [ ] **Step 2: Create `modules/cert_manager/outputs.tf`**

```hcl
output "namespace" {
  description = "Namespace where cert-manager is deployed"
  value       = kubernetes_namespace.cert_manager.metadata[0].name
}
```

- [ ] **Step 3: Update `modules/cert_manager/main.tf` to use variables**

Replace the existing content of `modules/cert_manager/main.tf` with:

```hcl
resource "kubernetes_namespace" "cert_manager" {
  metadata {
    name = var.namespace
    labels = {
      "cert-manager.io/disable-validation" = "true"
    }
  }
}

resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  version    = var.chart_version
  namespace  = kubernetes_namespace.cert_manager.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  set {
    name  = "installCRDs"
    value = "true"
  }

  depends_on = [kubernetes_namespace.cert_manager]
}

resource "kubernetes_manifest" "letsencrypt_issuer" {
  manifest = yamldecode(file("${path.module}/letsencrypt-clusterissuer.yaml"))
  depends_on = [helm_release.cert_manager]
}
```

- [ ] **Step 4: Commit**

```bash
git add eks-gitops-platform/modules/cert_manager/
git commit -m "refactor: cert_manager module — add variables.tf and outputs.tf"
```

---

## Task 6: istio Module — Add variables.tf and outputs.tf

**Files:**
- Create: `eks-gitops-platform/modules/istio/variables.tf`
- Create: `eks-gitops-platform/modules/istio/outputs.tf`
- Modify: `eks-gitops-platform/modules/istio/main.tf`

- [ ] **Step 1: Create `modules/istio/variables.tf`**

```hcl
variable "namespace" {
  description = "Namespace for Istio control plane"
  type        = string
  default     = "istio-system"
}

variable "chart_version" {
  description = "Istio Helm chart version (applies to base, istiod, and gateway)"
  type        = string
  default     = "1.21.0"
}
```

- [ ] **Step 2: Create `modules/istio/outputs.tf`**

```hcl
output "namespace" {
  description = "Namespace where Istio is deployed"
  value       = kubernetes_namespace.istio_system.metadata[0].name
}

output "ingress_gateway_service" {
  description = "Istio ingress gateway service name"
  value       = "istio-ingressgateway"
}
```

- [ ] **Step 3: Update `modules/istio/main.tf` to use variables**

Replace the existing content with:

```hcl
resource "kubernetes_namespace" "istio_system" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "istio_base" {
  name       = "istio-base"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "base"
  version    = var.chart_version
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  depends_on = [kubernetes_namespace.istio_system]
}

resource "helm_release" "istiod" {
  name       = "istiod"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "istiod"
  version    = var.chart_version
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  values = [file("${path.module}/istiod-values.yaml")]

  depends_on = [helm_release.istio_base]
}

resource "helm_release" "istio_ingress" {
  name       = "istio-ingressgateway"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "gateway"
  version    = var.chart_version
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  values = [file("${path.module}/ingress-values.yaml")]

  depends_on = [helm_release.istiod]
}
```

- [ ] **Step 4: Commit**

```bash
git add eks-gitops-platform/modules/istio/
git commit -m "refactor: istio module — add variables.tf and outputs.tf"
```

---

## Task 7: postgres Module — Add variables.tf and outputs.tf

**Files:**
- Create: `eks-gitops-platform/modules/postgres/variables.tf`
- Create: `eks-gitops-platform/modules/postgres/outputs.tf`
- Modify: `eks-gitops-platform/modules/postgres/main.tf`

- [ ] **Step 1: Create `modules/postgres/variables.tf`**

```hcl
variable "namespace" {
  description = "Namespace for PostgreSQL"
  type        = string
  default     = "app-namespace"
}

variable "chart_version" {
  description = "PostgreSQL Bitnami Helm chart version"
  type        = string
  default     = "12.5.2"
}
```

- [ ] **Step 2: Create `modules/postgres/outputs.tf`**

```hcl
output "namespace" {
  description = "Namespace where PostgreSQL is deployed"
  value       = kubernetes_namespace.app.metadata[0].name
}

output "service_name" {
  description = "PostgreSQL service name"
  value       = "postgresql"
}
```

- [ ] **Step 3: Update `modules/postgres/main.tf` to use variables**

Replace the existing content with:

```hcl
resource "kubernetes_namespace" "app" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "postgres" {
  name       = "postgresql"
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "postgresql"
  version    = var.chart_version
  namespace  = kubernetes_namespace.app.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.app]
}
```

- [ ] **Step 4: Commit**

```bash
git add eks-gitops-platform/modules/postgres/
git commit -m "refactor: postgres module — add variables.tf and outputs.tf"
```

---

## Task 8: vault Module — Fix Broken Manifest Reference and Restructure

**Files:**
- Rewrite: `eks-gitops-platform/modules/vault/main.tf`
- Create: `eks-gitops-platform/modules/vault/variables.tf`
- Create: `eks-gitops-platform/modules/vault/outputs.tf`

The current `modules/vault/main.tf` loads `vault-k8s-auth.yaml` via `yamldecode(file(...))` but that file is at `manifests/vault/vault-k8s-auth.yaml` (wrong path) AND the YAML contains multiple documents which `yamldecode` cannot handle. Fix: replace `kubernetes_manifest` with native `kubernetes_service_account` and `kubernetes_cluster_role_binding` resources.

Note: `vault/values.yaml` currently runs Vault in dev mode (`server.dev.enabled: true`). This is intentionally left as-is — production Vault HA config is a separate workstream.

- [ ] **Step 1: Create `modules/vault/variables.tf`**

```hcl
variable "namespace" {
  description = "Namespace for HashiCorp Vault"
  type        = string
  default     = "vault"
}

variable "chart_version" {
  description = "HashiCorp Vault Helm chart version"
  type        = string
  default     = "0.27.0"
}
```

- [ ] **Step 2: Create `modules/vault/outputs.tf`**

```hcl
output "namespace" {
  description = "Namespace where Vault is deployed"
  value       = kubernetes_namespace.vault.metadata[0].name
}

output "service_name" {
  description = "Vault service name"
  value       = "vault"
}
```

- [ ] **Step 3: Rewrite `modules/vault/main.tf`**

Replace the entire file with:

```hcl
resource "kubernetes_namespace" "vault" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "vault" {
  name       = "vault"
  repository = "https://helm.releases.hashicorp.com"
  chart      = "vault"
  version    = var.chart_version
  namespace  = kubernetes_namespace.vault.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.vault]
}

resource "kubernetes_service_account" "vault_auth" {
  metadata {
    name      = "vault-auth"
    namespace = kubernetes_namespace.vault.metadata[0].name
  }

  depends_on = [kubernetes_namespace.vault]
}

resource "kubernetes_cluster_role_binding" "vault_auth" {
  metadata {
    name = "role-tokenreview-binding"
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = "system:auth-delegator"
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.vault_auth.metadata[0].name
    namespace = kubernetes_namespace.vault.metadata[0].name
  }

  depends_on = [helm_release.vault]
}
```

- [ ] **Step 4: Commit**

```bash
git add eks-gitops-platform/modules/vault/
git commit -m "fix: vault module — replace broken kubernetes_manifest with native k8s resources; add variables.tf + outputs.tf"
```

---

## Task 9: flux Module — Add GitRepository + Kustomization Wiring

**Files:**
- Rewrite: `eks-gitops-platform/modules/flux/main.tf`
- Create: `eks-gitops-platform/modules/flux/variables.tf`
- Create: `eks-gitops-platform/modules/flux/outputs.tf`

- [ ] **Step 1: Create `modules/flux/variables.tf`**

```hcl
variable "namespace" {
  description = "Namespace for Flux system components"
  type        = string
  default     = "flux-system"
}

variable "chart_version" {
  description = "fluxcd-community/flux2 Helm chart version"
  type        = string
  default     = "2.10.0"
}

variable "github_repo_url" {
  description = "GitHub repository URL for Flux to sync (e.g. https://github.com/yourname/eks-gitops-platform)"
  type        = string
}

variable "github_branch" {
  description = "Git branch Flux watches for changes"
  type        = string
  default     = "main"
}

variable "flux_sync_path" {
  description = "Path within the repo that Flux syncs to the cluster"
  type        = string
  default     = "./flux-kustomize"
}
```

- [ ] **Step 2: Create `modules/flux/outputs.tf`**

```hcl
output "namespace" {
  description = "Namespace where Flux is deployed"
  value       = kubernetes_namespace.flux_system.metadata[0].name
}

output "git_repository_name" {
  description = "Name of the Flux GitRepository resource"
  value       = "eks-gitops-platform"
}
```

- [ ] **Step 3: Rewrite `modules/flux/main.tf`**

Replace the entire file with:

```hcl
resource "kubernetes_namespace" "flux_system" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "flux" {
  name       = "flux2"
  namespace  = kubernetes_namespace.flux_system.metadata[0].name
  repository = "https://fluxcd-community.github.io/helm-charts"
  chart      = "flux2"
  version    = var.chart_version

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.flux_system]
}

resource "kubernetes_manifest" "git_repository" {
  manifest = {
    apiVersion = "source.toolkit.fluxcd.io/v1"
    kind       = "GitRepository"
    metadata = {
      name      = "eks-gitops-platform"
      namespace = var.namespace
    }
    spec = {
      interval = "1m"
      url      = var.github_repo_url
      ref = {
        branch = var.github_branch
      }
    }
  }

  depends_on = [helm_release.flux]
}

resource "kubernetes_manifest" "kustomization" {
  manifest = {
    apiVersion = "kustomize.toolkit.fluxcd.io/v1"
    kind       = "Kustomization"
    metadata = {
      name      = "eks-gitops-platform"
      namespace = var.namespace
    }
    spec = {
      interval = "5m"
      path     = var.flux_sync_path
      prune    = true
      sourceRef = {
        kind = "GitRepository"
        name = "eks-gitops-platform"
      }
    }
  }

  depends_on = [kubernetes_manifest.git_repository]
}

# For private repos: uncomment and populate a GitHub PAT in a Kubernetes Secret.
# resource "kubernetes_secret" "flux_git_auth" {
#   metadata {
#     name      = "flux-git-auth"
#     namespace = var.namespace
#   }
#   data = {
#     username = "git"
#     password = var.github_pat  # add var.github_pat to variables.tf
#   }
#   depends_on = [kubernetes_namespace.flux_system]
# }
```

- [ ] **Step 4: Commit**

```bash
git add eks-gitops-platform/modules/flux/
git commit -m "feat: flux module — wire GitRepository + Kustomization; add variables.tf + outputs.tf"
```

---

## Task 10: Create Datadog Module — Full Stack with IRSA

**Files:**
- Create: `eks-gitops-platform/modules/datadog/main.tf`
- Create: `eks-gitops-platform/modules/datadog/variables.tf`
- Create: `eks-gitops-platform/modules/datadog/outputs.tf`
- Create: `eks-gitops-platform/modules/datadog/values.yaml`

- [ ] **Step 1: Create `modules/datadog/variables.tf`**

```hcl
variable "namespace" {
  description = "Namespace for Datadog agent"
  type        = string
  default     = "datadog"
}

variable "chart_version" {
  description = "Datadog Helm chart version"
  type        = string
  default     = "3.67.0"
}

variable "datadog_api_key" {
  description = "Datadog API key"
  type        = string
  sensitive   = true
}

variable "datadog_app_key" {
  description = "Datadog application key"
  type        = string
  sensitive   = true
}

variable "datadog_site" {
  description = "Datadog intake site (datadoghq.com or datadoghq.eu)"
  type        = string
  default     = "datadoghq.com"
}

variable "cluster_name" {
  description = "EKS cluster name — used to tag all Datadog telemetry"
  type        = string
}

variable "enable_npm" {
  description = "Enable Datadog Network Performance Monitoring"
  type        = bool
  default     = false
}

variable "oidc_provider_arn" {
  description = "ARN of the EKS OIDC provider (from module.eks.oidc_provider_arn)"
  type        = string
}

variable "oidc_provider_url" {
  description = "URL of the EKS OIDC provider (from module.eks.cluster_oidc_issuer_url)"
  type        = string
}
```

- [ ] **Step 2: Create `modules/datadog/outputs.tf`**

```hcl
output "namespace" {
  description = "Namespace where Datadog is deployed"
  value       = kubernetes_namespace.datadog.metadata[0].name
}

output "irsa_role_arn" {
  description = "IAM role ARN assigned to the Datadog agent via IRSA"
  value       = aws_iam_role.datadog_agent.arn
}
```

- [ ] **Step 3: Create `modules/datadog/values.yaml`**

```yaml
datadog:
  logs:
    enabled: true
    containerCollectAll: true
  apm:
    portEnabled: true
  kubeStateMetricsEnabled: true
  kubeStateMetricsCore:
    enabled: true

clusterAgent:
  enabled: true
  replicas: 2

datadog-crds:
  crds:
    datadogMetrics: true
```

- [ ] **Step 4: Create `modules/datadog/main.tf`**

```hcl
resource "kubernetes_namespace" "datadog" {
  metadata {
    name = var.namespace
  }
}

data "aws_iam_policy_document" "datadog_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${trimprefix(var.oidc_provider_url, "https://")}:sub"
      values   = ["system:serviceaccount:${var.namespace}:datadog-agent"]
    }

    condition {
      test     = "StringEquals"
      variable = "${trimprefix(var.oidc_provider_url, "https://")}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "datadog_agent" {
  name               = "datadog-agent-irsa"
  assume_role_policy = data.aws_iam_policy_document.datadog_assume_role.json
}

resource "aws_iam_role_policy_attachment" "datadog_ec2_readonly" {
  role       = aws_iam_role.datadog_agent.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ReadOnlyAccess"
}

resource "helm_release" "datadog" {
  name       = "datadog"
  repository = "https://helm.datadoghq.com"
  chart      = "datadog"
  version    = var.chart_version
  namespace  = kubernetes_namespace.datadog.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  set_sensitive {
    name  = "datadog.apiKey"
    value = var.datadog_api_key
  }

  set_sensitive {
    name  = "datadog.appKey"
    value = var.datadog_app_key
  }

  set {
    name  = "datadog.site"
    value = var.datadog_site
  }

  set {
    name  = "datadog.clusterName"
    value = var.cluster_name
  }

  set {
    name  = "datadog.networkMonitoring.enabled"
    value = tostring(var.enable_npm)
  }

  set {
    name  = "agents.serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = aws_iam_role.datadog_agent.arn
  }

  depends_on = [kubernetes_namespace.datadog]
}
```

- [ ] **Step 5: Validate root with backend skipped**

```bash
cd eks-gitops-platform/eks-gitops-platform
terraform init -backend=false -input=false
terraform validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 6: Commit**

```bash
git add eks-gitops-platform/modules/datadog/
git commit -m "feat: add Datadog module — APM, logs, cluster metrics, IRSA"
```

---

## Task 11: Remove Komodor Module

**Files:**
- Delete: `eks-gitops-platform/modules/komodor/` (entire directory)

- [ ] **Step 1: Delete the komodor module directory**

```bash
rm -rf eks-gitops-platform/eks-gitops-platform/modules/komodor
```

- [ ] **Step 2: Verify it's gone**

```bash
ls eks-gitops-platform/eks-gitops-platform/modules/
```

Expected: `cert_manager  datadog  flux  istio  komodor` is NOT in the list.

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "chore: remove komodor module — replaced by Datadog"
```

---

## Task 12: Rewrite bootstrap.sh Script

**Files:**
- Rewrite: `eks-gitops-platform/scripts/bootstrap.sh`

- [ ] **Step 1: Overwrite `scripts/bootstrap.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_ROOT="$(dirname "$SCRIPT_DIR")"
BOOTSTRAP_DIR="$TF_ROOT/bootstrap"

echo "==> Initializing bootstrap module (S3 + DynamoDB)..."

cd "$BOOTSTRAP_DIR"
terraform init -input=false
terraform apply -auto-approve -input=false

BUCKET=$(terraform output -raw state_bucket_name)
TABLE=$(terraform output -raw lock_table_name)
REGION=$(terraform output -raw aws_region)

echo "==> Writing $TF_ROOT/backend.tf..."

cat > "$TF_ROOT/backend.tf" <<BACKEND
# Generated by scripts/bootstrap.sh — do not edit manually.
terraform {
  backend "s3" {
    bucket         = "${BUCKET}"
    key            = "eks-gitops-platform/terraform.tfstate"
    region         = "${REGION}"
    dynamodb_table = "${TABLE}"
    encrypt        = true
  }
}
BACKEND

echo ""
echo "✅ Bootstrap complete."
echo "   State bucket : $BUCKET"
echo "   Lock table   : $TABLE"
echo "   Region       : $REGION"
echo ""
echo "Next steps:"
echo "  cd $TF_ROOT"
echo "  terraform init"
echo "  terraform apply"
```

- [ ] **Step 2: Make executable**

```bash
chmod +x eks-gitops-platform/eks-gitops-platform/scripts/bootstrap.sh
```

- [ ] **Step 3: Commit**

```bash
git add eks-gitops-platform/scripts/bootstrap.sh
git commit -m "feat: add bootstrap.sh — runs bootstrap/ and writes backend.tf automatically"
```

---

## Task 13: Rewrite one-shot-deploy.sh

**Files:**
- Rewrite: `eks-gitops-platform/scripts/one-shot-deploy.sh`

- [ ] **Step 1: Overwrite `scripts/one-shot-deploy.sh`**

```bash
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_ROOT="$(dirname "$SCRIPT_DIR")"

echo "==> EKS GitOps Platform — One-Shot Deploy"
echo ""

# Step 1: Bootstrap remote state if not already done
BOOTSTRAP_OUTPUT="$TF_ROOT/bootstrap/.terraform"
if [ ! -d "$BOOTSTRAP_OUTPUT" ]; then
  echo "==> Running bootstrap (first time only)..."
  bash "$SCRIPT_DIR/bootstrap.sh"
else
  echo "==> Bootstrap already initialized. Checking outputs..."
  cd "$TF_ROOT/bootstrap"
  if ! terraform output -raw state_bucket_name &>/dev/null 2>&1; then
    echo "==> Bootstrap state missing — re-running bootstrap..."
    bash "$SCRIPT_DIR/bootstrap.sh"
  else
    echo "==> Bootstrap already complete, skipping."
  fi
fi

# Step 2: Initialize root module
cd "$TF_ROOT"
echo ""
echo "==> Initializing Terraform root module..."
terraform init -input=false

# Step 3: Apply everything
echo ""
echo "==> Applying platform configuration..."
terraform apply -input=false

# Step 4: Show cluster status
echo ""
echo "==> Platform status:"
aws eks update-kubeconfig --name "$(terraform output -raw cluster_name)" --region "$(terraform output -raw aws_region 2>/dev/null || echo us-west-2)" 2>/dev/null || true
kubectl get pods -A 2>/dev/null || echo "  (kubectl not configured yet — run: aws eks update-kubeconfig --name <cluster_name>)"
kubectl get kustomizations -A 2>/dev/null || true
kubectl get gitrepositories -A 2>/dev/null || true

echo ""
echo "✅ One-shot deployment complete!"
```

- [ ] **Step 2: Make executable**

```bash
chmod +x eks-gitops-platform/eks-gitops-platform/scripts/one-shot-deploy.sh
```

- [ ] **Step 3: Commit**

```bash
git add eks-gitops-platform/scripts/one-shot-deploy.sh
git commit -m "fix: rewrite one-shot-deploy.sh — correct paths, single root apply, idempotent bootstrap"
```

---

## Task 14: GitHub Actions — terraform-plan.yml

**Files:**
- Create: `eks-gitops-platform/.github/workflows/terraform-plan.yml`

- [ ] **Step 1: Create the `.github/workflows/` directory and `terraform-plan.yml`**

```bash
mkdir -p eks-gitops-platform/.github/workflows
```

Create `.github/workflows/terraform-plan.yml`:

```yaml
name: Terraform Plan

on:
  pull_request:
    branches:
      - main

permissions:
  contents: read
  pull-requests: write

concurrency:
  group: terraform-plan-${{ github.ref }}
  cancel-in-progress: true

jobs:
  plan:
    name: Terraform Plan
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "~1.7"

      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: us-west-2

      - name: Terraform Format Check
        id: fmt
        run: terraform fmt -check -recursive
        working-directory: eks-gitops-platform

      - name: Terraform Init
        id: init
        run: terraform init -input=false
        working-directory: eks-gitops-platform

      - name: Terraform Validate
        id: validate
        run: terraform validate
        working-directory: eks-gitops-platform

      - name: Run tfsec
        uses: aquasecurity/tfsec-action@v1.0.3
        with:
          working_directory: eks-gitops-platform
          minimum_severity: HIGH
          soft_fail: false

      - name: Terraform Plan
        id: plan
        run: |
          terraform plan -no-color -input=false \
            -var="datadog_api_key=${{ secrets.DATADOG_API_KEY }}" \
            -var="datadog_app_key=${{ secrets.DATADOG_APP_KEY }}" \
            -var="github_repo_url=${{ secrets.TF_VAR_GITHUB_REPO_URL }}" \
            2>&1 | tee /tmp/plan.txt
          echo "exit_code=${PIPESTATUS[0]}" >> "$GITHUB_OUTPUT"
        working-directory: eks-gitops-platform

      - name: Post Plan as PR Comment
        uses: actions/github-script@v7
        if: always()
        env:
          PLAN_PATH: /tmp/plan.txt
        with:
          github-token: ${{ secrets.GITHUB_TOKEN }}
          script: |
            const fs = require('fs');
            const plan = fs.readFileSync(process.env.PLAN_PATH, 'utf8');
            const truncated = plan.length > 60000
              ? plan.substring(0, 60000) + '\n\n...[truncated — see Actions logs for full output]'
              : plan;
            const header = `## Terraform Plan — ${{ github.event.pull_request.head.sha }}`;
            const body = `${header}\n\n\`\`\`\n${truncated}\n\`\`\``;
            github.rest.issues.createComment({
              issue_number: context.issue.number,
              owner: context.repo.owner,
              repo: context.repo.repo,
              body,
            });
```

- [ ] **Step 2: Commit**

```bash
git add eks-gitops-platform/.github/workflows/terraform-plan.yml
git commit -m "feat: add GitHub Actions terraform-plan workflow (PR: fmt + validate + tfsec + plan comment)"
```

---

## Task 15: GitHub Actions — terraform-apply.yml

**Files:**
- Create: `eks-gitops-platform/.github/workflows/terraform-apply.yml`

- [ ] **Step 1: Create `.github/workflows/terraform-apply.yml`**

```yaml
name: Terraform Apply

on:
  push:
    branches:
      - main

concurrency:
  group: terraform-apply
  cancel-in-progress: false

jobs:
  apply:
    name: Terraform Apply
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "~1.7"

      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: us-west-2

      - name: Terraform Init
        run: terraform init -input=false
        working-directory: eks-gitops-platform

      - name: Terraform Plan
        run: |
          terraform plan -no-color -input=false \
            -var="datadog_api_key=${{ secrets.DATADOG_API_KEY }}" \
            -var="datadog_app_key=${{ secrets.DATADOG_APP_KEY }}" \
            -var="github_repo_url=${{ secrets.TF_VAR_GITHUB_REPO_URL }}"
        working-directory: eks-gitops-platform

      - name: Terraform Apply
        run: |
          terraform apply -auto-approve -input=false \
            -var="datadog_api_key=${{ secrets.DATADOG_API_KEY }}" \
            -var="datadog_app_key=${{ secrets.DATADOG_APP_KEY }}" \
            -var="github_repo_url=${{ secrets.TF_VAR_GITHUB_REPO_URL }}"
        working-directory: eks-gitops-platform
```

- [ ] **Step 2: Commit**

```bash
git add eks-gitops-platform/.github/workflows/terraform-apply.yml
git commit -m "feat: add GitHub Actions terraform-apply workflow (merge to main: plan + auto-apply)"
```

---

## Task 16: terraform.tfvars.example, .gitignore, and README

**Files:**
- Create: `eks-gitops-platform/terraform.tfvars.example`
- Modify: `eks-gitops-platform/.gitignore`
- Rewrite: `eks-gitops-platform/README.md`

- [ ] **Step 1: Create `terraform.tfvars.example`**

```hcl
# Copy this file to terraform.tfvars and fill in your values.
# IMPORTANT: Never commit terraform.tfvars — it is gitignored.

# ── AWS ─────────────────────────────────────────────────────────────────────
aws_region      = "us-west-2"
cluster_name    = "eks-gitops-cluster"
cluster_version = "1.30"
environment     = "prod"

# ── Networking ───────────────────────────────────────────────────────────────
vpc_cidr        = "10.0.0.0/16"
private_subnets = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
public_subnets  = ["10.0.101.0/24", "10.0.102.0/24", "10.0.103.0/24"]

# ── Datadog (sensitive — store in GitHub Secrets for CI) ─────────────────────
# Get these from: https://app.datadoghq.com/organization-settings/api-keys
datadog_api_key = "your-datadog-api-key"
datadog_app_key = "your-datadog-app-key"
datadog_site    = "datadoghq.com"   # datadoghq.eu for EU region
enable_npm      = false             # set true to enable Network Performance Monitoring

# ── Flux GitOps ──────────────────────────────────────────────────────────────
# Set this to YOUR fork of the repo — Flux will sync ./flux-kustomize from it
github_repo_url = "https://github.com/YOUR_USERNAME/eks-gitops-platform"
github_branch   = "main"
flux_sync_path  = "./flux-kustomize"
```

- [ ] **Step 2: Update `.gitignore`**

Append to the existing `.gitignore` file at `eks-gitops-platform/eks-gitops-platform/.gitignore`:

```
# Existing
.terraform/

# Added
terraform.tfvars
*.tfstate
*.tfstate.backup
.terraform.lock.hcl
/backend.tf
```

- [ ] **Step 3: Rewrite `README.md`**

Replace the contents of `eks-gitops-platform/README.md` with:

```markdown
# EKS GitOps Platform

Production-grade Kubernetes platform on AWS. Provisions EKS with Flux GitOps, Istio service mesh, cert-manager TLS, HashiCorp Vault, PostgreSQL, and Datadog full-stack observability — all via Terraform.

---

## Platform Components

| Component | Purpose | Namespace |
|---|---|---|
| EKS 1.30 | Managed Kubernetes cluster | — |
| Flux v2 | GitOps — syncs this repo to the cluster | `flux-system` |
| Istio 1.21 | Service mesh + ingress gateway | `istio-system` |
| cert-manager | Automatic TLS via Let's Encrypt | `cert-manager` |
| HashiCorp Vault | Secrets management | `vault` |
| PostgreSQL | Relational database | `app-namespace` |
| Datadog | Metrics + APM + logs + k8s state | `datadog` |

---

## Quickstart — Fork and Deploy

### 1. Prerequisites

- AWS CLI configured (`aws configure` or `AWS_PROFILE`)
- Terraform ≥ 1.7 (`brew install terraform`)
- kubectl (`brew install kubectl`)
- A Datadog account (free trial works)

### 2. Fork and clone

```bash
# Fork https://github.com/daringanitch/eks-gitops-platform on GitHub, then:
git clone https://github.com/YOUR_USERNAME/eks-gitops-platform.git
cd eks-gitops-platform/eks-gitops-platform
```

### 3. Configure your variables

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — fill in datadog_api_key, datadog_app_key, and your github_repo_url
```

### 4. Bootstrap remote state (first time only)

```bash
bash scripts/bootstrap.sh
```

This creates an S3 bucket + DynamoDB table and writes `backend.tf` automatically.

### 5. Deploy everything

```bash
terraform init
terraform apply
```

Or use the one-shot helper:

```bash
bash scripts/one-shot-deploy.sh
```

---

## GitHub Actions CI/CD

On every **pull request** → `terraform fmt` + `terraform validate` + `tfsec` + plan posted as PR comment.

On every **merge to main** → `terraform plan` + `terraform apply` (auto).

### Required GitHub Secrets

Go to `Settings → Secrets → Actions` in your fork and add:

| Secret | Value |
|---|---|
| `AWS_ACCESS_KEY_ID` | IAM access key with EKS/VPC/IAM permissions |
| `AWS_SECRET_ACCESS_KEY` | Corresponding secret key |
| `DATADOG_API_KEY` | From Datadog → Organization Settings → API Keys |
| `DATADOG_APP_KEY` | From Datadog → Organization Settings → Application Keys |
| `TF_VAR_GITHUB_REPO_URL` | Your fork URL: `https://github.com/YOUR_USERNAME/eks-gitops-platform` |

---

## Architecture

```
GitHub (your fork)
      │
      │ Flux polls every 1 min
      ▼
  flux-system (Flux v2)
      │ syncs ./flux-kustomize/
      ▼
  app-namespace (test-app)

  istio-system (Istio + ingress gateway)
  cert-manager (Let's Encrypt TLS)
  vault        (HashiCorp Vault)
  app-namespace (PostgreSQL)
  datadog      (Agent + Cluster Agent + APM)
```

---

## Repository Structure

```
eks-gitops-platform/          ← Terraform root
├── bootstrap/                ← Run once: provisions S3 + DynamoDB
├── modules/
│   ├── cert_manager/
│   ├── datadog/              ← Replaces Komodor
│   ├── flux/                 ← Includes GitRepository + Kustomization
│   ├── istio/
│   ├── postgres/
│   └── vault/
├── flux-kustomize/test-app/  ← Deployed by Flux as smoke test
├── manifests/                ← Reference manifests
├── scripts/
│   ├── bootstrap.sh
│   └── one-shot-deploy.sh
├── .github/workflows/
│   ├── terraform-plan.yml
│   └── terraform-apply.yml
├── main.tf
├── variables.tf
├── outputs.tf
├── providers.tf
├── backend.tf                ← Generated by bootstrap.sh
└── terraform.tfvars.example
```
```

- [ ] **Step 4: Commit everything**

```bash
git add eks-gitops-platform/terraform.tfvars.example \
        eks-gitops-platform/.gitignore \
        eks-gitops-platform/README.md
git commit -m "docs: add terraform.tfvars.example, update .gitignore and README with full onboarding guide"
```

---

## Self-Review Checklist

- [x] Bootstrap module (S3 + DynamoDB) — Task 1
- [x] providers.tf + backend.tf — Task 2
- [x] variables.tf single source of truth — Task 3
- [x] main.tf: fixed EKS args, wired all modules, removed duplicates — Task 4
- [x] cert_manager module: variables.tf + outputs.tf — Task 5
- [x] istio module: variables.tf + outputs.tf — Task 6
- [x] postgres module: variables.tf + outputs.tf — Task 7
- [x] vault module: fixed manifest path, native k8s resources — Task 8
- [x] flux module: GitRepository + Kustomization wired — Task 9
- [x] Datadog module: full stack + IRSA — Task 10
- [x] Komodor removed — Task 11
- [x] bootstrap.sh rewritten — Task 12
- [x] one-shot-deploy.sh rewritten — Task 13
- [x] terraform-plan.yml — Task 14
- [x] terraform-apply.yml — Task 15
- [x] terraform.tfvars.example + .gitignore + README — Task 16
