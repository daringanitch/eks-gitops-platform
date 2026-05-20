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

variable "postgres_password" {
  description = "PostgreSQL superuser password — store in GitHub Secrets"
  type        = string
  sensitive   = true
}

variable "postgres_user_password" {
  description = "PostgreSQL application user password — store in GitHub Secrets"
  type        = string
  sensitive   = true
}

variable "letsencrypt_email" {
  description = "Email for Let's Encrypt ACME registration — must be a real address"
  type        = string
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
