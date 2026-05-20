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
