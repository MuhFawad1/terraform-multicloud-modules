# A production AKS cluster for the fleet, the CI identity that applies this
# configuration, and the cluster's registration with the Argo CD hub.

terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0, < 6.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 3.0, < 4.0"
    }
  }

  # backend "azurerm" {
  #   resource_group_name  = "tfstate"
  #   storage_account_name = "acmetfstate"
  #   container_name       = "platform"
  #   key                  = "payments-prod-weu.tfstate"
  #   use_azuread_auth     = true
  # }
}

variable "subscription_id" {
  type    = string
  default = "00000000-0000-0000-0000-000000000000"
}

variable "location" {
  type    = string
  default = "westeurope"
}

variable "argocd" {
  description = "Entra workload identity of Argo CD on the hub cluster."
  type = object({
    principal_id = string
    client_id    = string
    tenant_id    = string
  })
  default = {
    principal_id = "44444444-4444-4444-4444-444444444444"
    client_id    = "55555555-5555-5555-5555-555555555555"
    tenant_id    = "00000000-0000-0000-0000-000000000001"
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "argocd-hub"
}

module "platform" {
  source = "../../modules/azure-aks-platform"

  name                   = "payments-prod-weu"
  environment            = "prod"
  location               = var.location
  admin_group_object_ids = ["66666666-6666-6666-6666-666666666666"]
  argocd_principal_id    = var.argocd.principal_id
}

resource "azurerm_resource_group" "ci" {
  name     = "payments-platform-ci"
  location = var.location
}

module "ci" {
  source = "../../modules/github-oidc-azure"

  name                = "payments-platform-deploy"
  resource_group_name = azurerm_resource_group.ci.name
  location            = var.location
  repository          = "acme/payments-platform"
  environment         = "production"
  role_assignments = [{
    role  = "Contributor"
    scope = "/subscriptions/${var.subscription_id}"
  }]
}

module "registration" {
  source = "../../modules/argocd-cluster"

  name            = module.platform.cluster_name
  server          = module.platform.cluster_endpoint
  ca_data         = module.platform.cluster_ca_certificate
  cloud           = module.platform.fleet_labels.cloud
  environment     = module.platform.fleet_labels.env
  azure_client_id = var.argocd.client_id
  azure_tenant_id = var.argocd.tenant_id
}

output "workload_identities" {
  value = module.platform.workload_identities
}

output "secret_store" {
  value = module.platform.secret_store
}

output "ci_client_id" {
  value = module.ci.client_id
}
