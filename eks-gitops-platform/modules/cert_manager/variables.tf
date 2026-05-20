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

variable "letsencrypt_email" {
  description = "Email address for Let's Encrypt ACME registration and expiry notifications"
  type        = string
}
