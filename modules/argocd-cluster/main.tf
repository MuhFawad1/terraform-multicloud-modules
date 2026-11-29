terraform {
  required_version = ">= 1.10"
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 3.0, < 4.0"
    }
  }
}

# Registers a cluster with the Argo CD hub as a labelled cluster Secret: the only step
# needed for gitops-argocd-fleet to install the platform on it (that repo's ADR 0001).
# Configure the kubernetes provider for the HUB cluster, not the registered one.

variable "name" {
  description = "Cluster name as Argo CD shows it."
  type        = string
}

variable "server" {
  description = "Kubernetes API URL of the registered cluster."
  type        = string
}

variable "ca_data" {
  description = "Base64-encoded CA certificate of the registered cluster."
  type        = string
}

variable "cloud" {
  description = "Value of the cloud label, which selects the fleet's per-cloud values."
  type        = string

  validation {
    condition     = contains(["aws", "azure", "gcp"], var.cloud)
    error_message = "cloud must be aws, azure or gcp."
  }
}

variable "environment" {
  description = "Value of the env label."
  type        = string
}

variable "revision" {
  description = "Fleet revision (branch or tag) this cluster follows."
  type        = string
  default     = "main"
}

variable "aws_role_arn" {
  description = "AWS: IAM role Argo CD assumes for this cluster (the platform module's argocd_role_arn)."
  type        = string
  default     = null
}

variable "aws_cluster_name" {
  description = "AWS: EKS cluster name, if it differs from name."
  type        = string
  default     = null
}

variable "azure_client_id" {
  description = "Azure: client ID of the Argo CD workload identity on the hub."
  type        = string
  default     = null
}

variable "azure_tenant_id" {
  description = "Azure: tenant of that identity."
  type        = string
  default     = null
}

variable "namespace" {
  description = "Namespace Argo CD runs in on the hub."
  type        = string
  default     = "argocd"
}

locals {
  tls = { insecure = false, caData = var.ca_data }

  # No long-lived tokens: Argo CD gets short-lived credentials from each cloud.
  config = {
    aws = {
      awsAuthConfig   = { clusterName = coalesce(var.aws_cluster_name, var.name), roleARN = var.aws_role_arn }
      tlsClientConfig = local.tls
    }
    gcp = {
      execProviderConfig = {
        command    = "argocd-k8s-auth"
        args       = ["gcp"]
        apiVersion = "client.authentication.k8s.io/v1beta1"
      }
      tlsClientConfig = local.tls
    }
    azure = {
      execProviderConfig = {
        command    = "argocd-k8s-auth"
        args       = ["azure"]
        apiVersion = "client.authentication.k8s.io/v1beta1"
        env = {
          AAD_LOGIN_METHOD           = "workloadidentity"
          AAD_ENVIRONMENT_NAME       = "AzurePublicCloud"
          AZURE_CLIENT_ID            = var.azure_client_id
          AZURE_TENANT_ID            = var.azure_tenant_id
          AZURE_AUTHORITY_HOST       = "https://login.microsoftonline.com/"
          AZURE_FEDERATED_TOKEN_FILE = "/var/run/secrets/azure/tokens/azure-identity-token"
        }
      }
      tlsClientConfig = local.tls
    }
  }
}

resource "kubernetes_secret_v1" "cluster" {
  metadata {
    name      = "cluster-${var.name}"
    namespace = var.namespace
    labels = {
      "argocd.argoproj.io/secret-type" = "cluster"
      cloud                            = var.cloud
      env                              = var.environment
    }
    annotations = {
      "fleet.gitops/revision" = var.revision
    }
  }

  data = {
    name   = var.name
    server = var.server
    config = jsonencode(local.config[var.cloud])
  }

  lifecycle {
    precondition {
      condition     = var.cloud != "aws" || var.aws_role_arn != null
      error_message = "Registering an EKS cluster needs aws_role_arn."
    }
    precondition {
      condition     = var.cloud != "azure" || (var.azure_client_id != null && var.azure_tenant_id != null)
      error_message = "Registering an AKS cluster needs azure_client_id and azure_tenant_id."
    }
  }
}

output "secret_name" {
  description = "Name of the cluster Secret on the hub."
  value       = kubernetes_secret_v1.cluster.metadata[0].name
}
