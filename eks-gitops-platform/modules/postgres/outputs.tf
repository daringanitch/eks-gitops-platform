output "namespace" {
  description = "Namespace where PostgreSQL is deployed"
  value       = kubernetes_namespace.app.metadata[0].name
}

output "service_name" {
  description = "PostgreSQL service name"
  value       = "postgresql"
}
