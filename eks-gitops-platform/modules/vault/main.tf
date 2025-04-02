# vault/main.tf
resource "kubernetes_namespace" "vault" {
  metadata {
    name = "vault"
  }
}

resource "helm_release" "vault" {
  name       = "vault"
  repository = "https://helm.releases.hashicorp.com"
  chart      = "vault"
  version    = "0.27.0"
  namespace  = kubernetes_namespace.vault.metadata[0].name

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.vault]
}

resource "kubernetes_manifest" "vault_auth_config" {
  manifest = yamldecode(file("${path.module}/vault-k8s-auth.yaml"))
  depends_on = [helm_release.vault]
}

# vault/outputs.tf
output "vault_namespace" {
  value = kubernetes_namespace.vault.metadata[0].name
}
