variable "name" {
  description = "Cluster name, also used as the prefix for every resource."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,19}[a-z0-9]$", var.name))
    error_message = "name must be 3-21 lowercase letters, digits or hyphens (service account IDs derive from it)."
  }
}

variable "environment" {
  description = "Environment label (dev, staging, prod). Becomes the env label of the Argo CD cluster Secret."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod."
  }
}

variable "project_id" {
  description = "Project that hosts the cluster, its network and the gateway secret."
  type        = string
}

variable "region" {
  description = "Region of the regional (three-zone) cluster, such as \"europe-west2\"."
  type        = string
}

variable "release_channel" {
  description = "GKE release channel. Google upgrades the control plane and nodes within it."
  type        = string
  default     = "REGULAR"

  validation {
    condition     = contains(["RAPID", "REGULAR", "STABLE"], var.release_channel)
    error_message = "release_channel must be RAPID, REGULAR or STABLE."
  }
}

variable "subnet_cidr" {
  description = "Primary range of the node subnet."
  type        = string
  default     = "10.60.0.0/20"
}

variable "pods_cidr" {
  description = "Secondary range for pods (VPC-native)."
  type        = string
  default     = "10.64.0.0/14"
}

variable "services_cidr" {
  description = "Secondary range for Services."
  type        = string
  default     = "10.68.0.0/20"
}

variable "master_ipv4_cidr" {
  description = "/28 for the control plane's private endpoint."
  type        = string
  default     = "172.16.0.0/28"
}

variable "master_authorized_cidrs" {
  description = "CIDRs allowed to reach the public control-plane endpoint. Empty makes the endpoint private."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.master_authorized_cidrs, "0.0.0.0/0")
    error_message = "Do not open the Kubernetes API to 0.0.0.0/0; list the CIDRs that need it."
  }
}

variable "machine_type" {
  description = "Machine type of the workload node pool."
  type        = string
  default     = "e2-standard-4"
}

variable "node_scaling" {
  description = "Total node count bounds across all zones of the region."
  type = object({
    min = number
    max = number
  })
  default = { min = 3, max = 9 }

  validation {
    condition     = var.node_scaling.min >= 1 && var.node_scaling.min <= var.node_scaling.max
    error_message = "node_scaling must satisfy 1 <= min <= max."
  }
}

variable "deletion_protection" {
  description = "Refuse to destroy the cluster. Turn off only to tear an environment down."
  type        = bool
  default     = true
}

variable "vertex_ai_enabled" {
  description = "Let the gateway call Claude on Vertex AI in this project."
  type        = bool
  default     = true
}

variable "argocd_service_account" {
  description = "Google service account the Argo CD hub uses for this cluster. Null skips the grant."
  type        = string
  default     = null
}

variable "gateway_secret_name" {
  description = "Secret Manager ID of the gateway secret. The fleet's ExternalSecret reads \"llm-gateway\"."
  type        = string
  default     = "llm-gateway"
}

variable "labels" {
  description = "Labels added to every resource that supports them."
  type        = map(string)
  default     = {}
}
