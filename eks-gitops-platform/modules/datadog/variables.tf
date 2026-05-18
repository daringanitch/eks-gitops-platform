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
