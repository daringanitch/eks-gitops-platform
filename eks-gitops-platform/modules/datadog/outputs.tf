output "namespace" {
  description = "Namespace where Datadog is deployed"
  value       = kubernetes_namespace.datadog.metadata[0].name
}

output "irsa_role_arn" {
  description = "IAM role ARN assigned to the Datadog agent via IRSA"
  value       = aws_iam_role.datadog_agent.arn
}
