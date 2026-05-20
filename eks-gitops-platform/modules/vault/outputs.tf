output "namespace" {
  description = "Namespace where Vault is deployed"
  value       = kubernetes_namespace.vault.metadata[0].name
}

output "service_name" {
  description = "Vault service name"
  value       = "vault"
}
