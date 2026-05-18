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
