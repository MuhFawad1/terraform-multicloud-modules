# A production EKS cluster for the fleet, the CI role that applies this configuration,
# and the cluster's registration with the Argo CD hub.

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 3.0, < 4.0"
    }
  }

  # backend "s3" {
  #   bucket       = "acme-terraform-state"
  #   key          = "platform/payments-prod-use1.tfstate"
  #   region       = "us-east-1"
  #   use_lockfile = true
  # }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "argocd_role_arn" {
  description = "Role the Argo CD hub assumes for this cluster."
  type        = string
  default     = "arn:aws:iam::111122223333:role/argocd-fleet"
}

variable "hub_kubeconfig_context" {
  description = "kubeconfig context of the Argo CD hub cluster."
  type        = string
  default     = "argocd-hub"
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { owner = "platform-team", cost-center = "payments" }
  }
}

# The Argo CD hub, where the cluster Secret is written.
provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = var.hub_kubeconfig_context
}

module "platform" {
  source = "../../modules/aws-eks-platform"

  name               = "payments-prod-use1"
  environment        = "prod"
  argocd_role_arn    = var.argocd_role_arn
  bedrock_model_arns = ["arn:aws:bedrock:${var.region}::foundation-model/anthropic.claude-opus-5-5"]
}

module "ci" {
  source = "../../modules/github-oidc-aws"

  role_name   = "payments-platform-deploy"
  repository  = "acme/payments-platform"
  environment = "production"
  policy_arns = ["arn:aws:iam::aws:policy/PowerUserAccess"]
}

module "registration" {
  source = "../../modules/argocd-cluster"

  name         = module.platform.cluster_name
  server       = module.platform.cluster_endpoint
  ca_data      = module.platform.cluster_ca_certificate
  cloud        = module.platform.fleet_labels.cloud
  environment  = module.platform.fleet_labels.env
  aws_role_arn = var.argocd_role_arn
}

output "workload_identities" {
  value = module.platform.workload_identities
}

output "secret_store" {
  value = module.platform.secret_store
}

output "ci_role_arn" {
  value = module.ci.role_arn
}
