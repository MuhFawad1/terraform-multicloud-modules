variable "name" {
  description = "Cluster name, also used as the prefix for every resource."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.name))
    error_message = "name must be 3-32 lowercase letters, digits or hyphens, starting with a letter."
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

variable "location" {
  description = "Azure region, such as \"westeurope\"."
  type        = string
}

variable "kubernetes_version" {
  description = "AKS minor version, such as \"1.36\". Patches are applied by the automatic upgrade channel."
  type        = string
  default     = "1.36"
}

variable "vnet_cidr" {
  description = "Virtual network CIDR. Nodes use a /20 subnet; pods use the overlay range and take no VNet addresses."
  type        = string
  default     = "10.50.0.0/16"
}

variable "pod_cidr" {
  description = "Azure CNI Overlay pod range. Must not overlap the VNet or anything it peers with."
  type        = string
  default     = "192.168.0.0/16"
}

variable "api_server_authorized_cidrs" {
  description = "CIDRs allowed to reach the public API server. Empty makes the cluster private (no public API endpoint)."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.api_server_authorized_cidrs, "0.0.0.0/0")
    error_message = "Do not open the Kubernetes API to 0.0.0.0/0; list the CIDRs that need it."
  }
}

variable "admin_group_object_ids" {
  description = "Entra ID groups that get cluster admin through Azure RBAC."
  type        = list(string)
  default     = []
}

variable "system_node_size" {
  description = "VM size of the system node pool (critical add-ons only)."
  type        = string
  default     = "Standard_D4ds_v5"
}

variable "user_node_size" {
  description = "VM size of the workload node pool."
  type        = string
  default     = "Standard_D4ds_v5"
}

variable "user_node_scaling" {
  description = "Autoscaler bounds of the workload node pool."
  type = object({
    min = number
    max = number
  })
  default = { min = 3, max = 9 }

  validation {
    condition     = var.user_node_scaling.min >= 1 && var.user_node_scaling.min <= var.user_node_scaling.max
    error_message = "user_node_scaling must satisfy 1 <= min <= max."
  }
}

variable "zones" {
  description = "Availability zones for the node pools."
  type        = list(string)
  default     = ["1", "2", "3"]
}

variable "argocd_principal_id" {
  description = "Object ID of the identity the Argo CD hub uses for this cluster. Null skips the role assignment."
  type        = string
  default     = null
}

variable "openai_account_id" {
  description = "Resource ID of an Azure OpenAI account the gateway may call with its identity. Null skips it."
  type        = string
  default     = null
}

variable "log_retention_days" {
  description = "Retention of the Log Analytics workspace."
  type        = number
  default     = 90
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
