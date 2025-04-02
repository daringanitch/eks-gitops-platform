# postgres/main.tf
resource "kubernetes_namespace" "app" {
  metadata {
    name = "app-namespace"
  }
}

resource "helm_release" "postgres" {
  name       = "postgresql"
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "postgresql"
  version    = "12.5.2"
  namespace  = kubernetes_namespace.app.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.app]
}

# postgres/outputs.tf
output "postgres_namespace" {
  value = kubernetes_namespace.app.metadata[0].name
}

# postgres/variables.tf
# (optional: db name, user, password, storage size)
