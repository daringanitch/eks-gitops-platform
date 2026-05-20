resource "kubernetes_namespace" "cert_manager" {
  metadata {
    name = var.namespace
    labels = {
      "cert-manager.io/disable-validation" = "true"
    }
  }
}

resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  version    = var.chart_version
  namespace  = kubernetes_namespace.cert_manager.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  set {
    name  = "installCRDs"
    value = "true"
  }

  depends_on = [kubernetes_namespace.cert_manager]
}

resource "kubernetes_manifest" "letsencrypt_issuer" {
  manifest   = yamldecode(templatefile("${path.module}/letsencrypt-clusterissuer.yaml", {
    letsencrypt_email = var.letsencrypt_email
  }))
  depends_on = [helm_release.cert_manager]
}
