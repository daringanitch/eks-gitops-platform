resource "kubernetes_namespace" "flux_system" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "flux" {
  name       = "flux2"
  namespace  = kubernetes_namespace.flux_system.metadata[0].name
  repository = "https://fluxcd-community.github.io/helm-charts"
  chart      = "flux2"
  version    = var.chart_version

  values = [file("${path.module}/values.yaml")]

  depends_on = [kubernetes_namespace.flux_system]
}

resource "kubernetes_manifest" "git_repository" {
  manifest = {
    apiVersion = "source.toolkit.fluxcd.io/v1"
    kind       = "GitRepository"
    metadata = {
      name      = "eks-gitops-platform"
      namespace = var.namespace
    }
    spec = {
      interval = "1m"
      url      = var.github_repo_url
      ref = {
        branch = var.github_branch
      }
    }
  }

  depends_on = [helm_release.flux]
}

resource "kubernetes_manifest" "kustomization" {
  manifest = {
    apiVersion = "kustomize.toolkit.fluxcd.io/v1"
    kind       = "Kustomization"
    metadata = {
      name      = "eks-gitops-platform"
      namespace = var.namespace
    }
    spec = {
      interval = "5m"
      path     = var.flux_sync_path
      prune    = true
      sourceRef = {
        kind = "GitRepository"
        name = "eks-gitops-platform"
      }
    }
  }

  depends_on = [kubernetes_manifest.git_repository]
}

# For private repos: uncomment and populate a GitHub PAT in a Kubernetes Secret.
# resource "kubernetes_secret" "flux_git_auth" {
#   metadata {
#     name      = "flux-git-auth"
#     namespace = var.namespace
#   }
#   data = {
#     username = "git"
#     password = var.github_pat  # add var.github_pat to variables.tf
#   }
#   depends_on = [kubernetes_namespace.flux_system]
# }
