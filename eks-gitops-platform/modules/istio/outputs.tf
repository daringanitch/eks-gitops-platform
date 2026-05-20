output "namespace" {
  description = "Namespace where Istio is deployed"
  value       = kubernetes_namespace.istio_system.metadata[0].name
}

output "ingress_gateway_service" {
  description = "Istio ingress gateway service name"
  value       = "istio-ingressgateway"
}
