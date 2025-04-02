# flux/main.tf
resource "kubernetes_namespace" "flux_system" {
  metadata {
    name = "flux-system"
  }
}

resource "helm_release" "flux" {
  name       = "flux2"
  namespace  = kubernetes_namespace.flux_system.metadata[0].name
  repository = "https://fluxcd-community.github.io/helm-charts"
  chart      = "flux2"
  version    = "2.10.0"

  values = [file("${path.module}/values.yaml")]

  depends_on = [
    kubernetes_namespace.flux_system
  ]
}

# flux/outputs.tf
output "flux_namespace" {
  value = kubernetes_namespace.flux_system.metadata[0].name
}

# flux/variables.tf
# (optional — define custom values or cluster name if needed)
