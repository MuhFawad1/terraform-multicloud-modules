# A production GKE cluster for the fleet, the CI identity that applies this
# configuration, and the cluster's registration with the Argo CD hub.

terraform {
  required_version = ">= 1.10"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0, < 9.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 3.0, < 4.0"
    }
  }

  # backend "gcs" {
  #   bucket = "acme-terraform-state"
  #   prefix = "platform/payments-prod-euw2"
  # }
}

variable "project_id" {
  type    = string
  default = "acme-ml-prod"
}

variable "region" {
  type    = string
  default = "europe-west2"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "argocd-hub"
}

module "platform" {
  source = "../../modules/gcp-gke-platform"

  name                   = "payments-prod-euw2"
  environment            = "prod"
  project_id             = var.project_id
  region                 = var.region
  argocd_service_account = "argocd-fleet@acme-platform-prod.iam.gserviceaccount.com"
}

module "ci" {
  source = "../../modules/github-oidc-gcp"

  project_id         = var.project_id
  service_account_id = "payments-platform-deploy"
  repository         = "acme/payments-platform"
  environment        = "production"
  project_roles      = ["roles/container.admin", "roles/compute.networkAdmin", "roles/iam.serviceAccountAdmin"]
}

# Cluster-admin for the Argo CD hub on this cluster only, through Kubernetes RBAC.
data "google_client_config" "current" {}

provider "kubernetes" {
  alias                  = "cluster"
  host                   = module.platform.cluster_endpoint
  cluster_ca_certificate = base64decode(module.platform.cluster_ca_certificate)
  token                  = data.google_client_config.current.access_token
}

resource "kubernetes_cluster_role_binding_v1" "argocd" {
  provider = kubernetes.cluster

  metadata {
    name = module.platform.argocd_cluster_role_binding.name
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = module.platform.argocd_cluster_role_binding.role
  }
  subject {
    api_group = "rbac.authorization.k8s.io"
    kind      = "User"
    name      = module.platform.argocd_cluster_role_binding.subject
  }
}

module "registration" {
  source = "../../modules/argocd-cluster"

  name        = module.platform.cluster_name
  server      = module.platform.cluster_endpoint
  ca_data     = module.platform.cluster_ca_certificate
  cloud       = module.platform.fleet_labels.cloud
  environment = module.platform.fleet_labels.env
}

output "workload_identities" {
  value = module.platform.workload_identities
}

output "secret_store" {
  value = module.platform.secret_store
}

output "ci" {
  value = { workload_identity_provider = module.ci.workload_identity_provider, service_account = module.ci.service_account }
}
