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
