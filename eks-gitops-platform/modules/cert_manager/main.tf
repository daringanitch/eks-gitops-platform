# cert_manager/main.tf
resource "kubernetes_namespace" "cert_manager" {
  metadata {
    name = "cert-manager"
    labels = {
      "cert-manager.io/disable-validation" = "true"
    }
  }
}

resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  version    = "v1.14.3"
  namespace  = kubernetes_namespace.cert_manager.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  set {
    name  = "installCRDs"
    value = "true"
  }

  depends_on = [kubernetes_namespace.cert_manager]
}

resource "kubernetes_manifest" "letsencrypt_issuer" {
  manifest = yamldecode(file("${path.module}/letsencrypt-clusterissuer.yaml"))
  depends_on = [helm_release.cert_manager]
}

# cert_manager/outputs.tf
output "cert_manager_namespace" {
  value = kubernetes_namespace.cert_manager.metadata[0].name
}

# cert_manager/variables.tf
# (optional inputs for custom email or staging/production selection)
