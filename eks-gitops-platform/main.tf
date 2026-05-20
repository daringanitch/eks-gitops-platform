data "aws_availability_zones" "available" {}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "eks-vpc"
  cidr = var.vpc_cidr

  azs             = slice(data.aws_availability_zones.available.names, 0, 3)
  private_subnets = var.private_subnets
  public_subnets  = var.public_subnets

  enable_nat_gateway = true
  single_nat_gateway = true

  tags = {
    Terraform   = "true"
    Environment = var.environment
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "20.8.4"

  cluster_name                   = var.cluster_name
  cluster_version                = var.cluster_version
  subnet_ids                     = module.vpc.private_subnets
  vpc_id                         = module.vpc.vpc_id
  cluster_endpoint_public_access = true

  enable_irsa = true

  eks_managed_node_group_defaults = {
    instance_types = ["t3.medium"]
  }

  eks_managed_node_groups = {
    default = {
      desired_size   = 3
      max_size       = 4
      min_size       = 2
      instance_types = ["t3.medium"]
      capacity_type  = "ON_DEMAND"
    }
  }

  tags = {
    Environment = var.environment
    Terraform   = "true"
  }
}

module "cert_manager" {
  source = "./modules/cert_manager"

  letsencrypt_email = var.letsencrypt_email

  depends_on = [module.eks]
}

module "istio" {
  source = "./modules/istio"

  depends_on = [module.eks]
}

module "vault" {
  source = "./modules/vault"

  depends_on = [module.eks]
}

module "postgres" {
  source = "./modules/postgres"

  postgres_password      = var.postgres_password
  postgres_user_password = var.postgres_user_password

  depends_on = [module.eks]
}

module "flux" {
  source = "./modules/flux"

  github_repo_url = var.github_repo_url
  github_branch   = var.github_branch
  flux_sync_path  = var.flux_sync_path

  depends_on = [module.eks]
}

module "datadog" {
  source = "./modules/datadog"

  datadog_api_key   = var.datadog_api_key
  datadog_app_key   = var.datadog_app_key
  datadog_site      = var.datadog_site
  cluster_name      = var.cluster_name
  enable_npm        = var.enable_npm
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.cluster_oidc_issuer_url

  depends_on = [module.eks]
}
