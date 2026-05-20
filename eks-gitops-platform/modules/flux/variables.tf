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
