resource "kubernetes_namespace" "app" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "postgres" {
  name       = "postgresql"
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "postgresql"
  version    = var.chart_version
  namespace  = kubernetes_namespace.app.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  set_sensitive {
    name  = "auth.postgresPassword"
    value = var.postgres_password
  }

  set_sensitive {
    name  = "auth.password"
    value = var.postgres_user_password
  }

  depends_on = [kubernetes_namespace.app]
}
