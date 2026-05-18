output "namespace" {
  description = "Namespace where Flux is deployed"
  value       = kubernetes_namespace.flux_system.metadata[0].name
}

output "git_repository_name" {
  description = "Name of the Flux GitRepository resource"
  value       = "eks-gitops-platform"
}
