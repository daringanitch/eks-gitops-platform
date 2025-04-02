# istio/main.tf
resource "kubernetes_namespace" "istio_system" {
  metadata {
    name = "istio-system"
  }
}

resource "helm_release" "istio_base" {
  name       = "istio-base"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "base"
  version    = "1.21.0"
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  depends_on = [kubernetes_namespace.istio_system]
}

resource "helm_release" "istiod" {
  name       = "istiod"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "istiod"
  version    = "1.21.0"
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  values = [file("${path.module}/istiod-values.yaml")]

  depends_on = [helm_release.istio_base]
}

resource "helm_release" "istio_ingress" {
  name       = "istio-ingressgateway"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "gateway"
  version    = "1.21.0"
  namespace  = kubernetes_namespace.istio_system.metadata[0].name

  values = [file("${path.module}/ingress-values.yaml")]

  depends_on = [helm_release.istiod]
}

# istio/outputs.tf
output "istio_namespace" {
  value = kubernetes_namespace.istio_system.metadata[0].name
}

# istio/variables.tf
# (optional: can define version, values, or namespace name here)
