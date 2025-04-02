# komodor/main.tf
resource "kubernetes_namespace" "komodor" {
  metadata {
    name = "komodor"
  }
}

resource "helm_release" "komodor_agent" {
  name       = "komodor-agent"
  repository = "https://helm-charts.komodor.io"
  chart      = "komodor-agent"
  version    = "1.5.1"
  namespace  = kubernetes_namespace.komodor.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.komodor]
}

# komodor/outputs.tf
output "komodor_namespace" {
  value = kubernetes_namespace.komodor.metadata[0].name
}

# komodor/variables.tf
# (optional: apiKey or secret reference)
