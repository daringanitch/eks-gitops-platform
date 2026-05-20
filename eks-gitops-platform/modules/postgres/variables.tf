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

variable "postgres_password" {
  description = "PostgreSQL superuser password"
  type        = string
  sensitive   = true
}

variable "postgres_user_password" {
  description = "PostgreSQL application user password"
  type        = string
  sensitive   = true
}
