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

variable "kubernetes_version" {
  description = "EKS minor version, such as \"1.36\"."
  type        = string
  default     = "1.36"
}

variable "vpc_cidr" {
  description = "VPC CIDR. Split into one public and one private subnet per availability zone."
  type        = string
  default     = "10.40.0.0/16"
}

variable "availability_zone_count" {
  description = "Number of availability zones to spread subnets and nodes across."
  type        = number
  default     = 3

  validation {
    condition     = var.availability_zone_count >= 2 && var.availability_zone_count <= 4
    error_message = "Use 2 to 4 availability zones."
  }
}

variable "nat_gateway_per_az" {
  description = "One NAT gateway per zone (survives a zone outage) or a single shared one (cheaper, for dev)."
  type        = bool
  default     = true
}

variable "public_endpoint_cidrs" {
  description = "CIDRs allowed to reach the Kubernetes API over the internet. Empty keeps the endpoint private."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.public_endpoint_cidrs, "0.0.0.0/0")
    error_message = "Do not open the Kubernetes API to 0.0.0.0/0; list the CIDRs that need it."
  }
}

variable "node_instance_types" {
  description = "Instance types for the managed node group, in order of preference."
  type        = list(string)
  default     = ["m7i.large", "m6i.large"]
}

variable "node_scaling" {
  description = "Node group size."
  type = object({
    min     = number
    desired = number
    max     = number
  })
  default = { min = 3, desired = 3, max = 9 }

  validation {
    condition     = var.node_scaling.min <= var.node_scaling.desired && var.node_scaling.desired <= var.node_scaling.max
    error_message = "node_scaling must satisfy min <= desired <= max."
  }
}

variable "log_retention_days" {
  description = "Retention for control-plane and VPC flow logs."
  type        = number
  default     = 90
}

variable "argocd_role_arn" {
  description = "IAM role that the Argo CD hub assumes to manage this cluster. Null skips the access entry."
  type        = string
  default     = null
}

variable "bedrock_model_arns" {
  description = "Bedrock foundation-model and inference-profile ARNs the gateway may invoke."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}

variable "gateway_secret_name" {
  description = "Secrets Manager name of the gateway secret. The fleet's ExternalSecret reads \"llm-gateway\"; clusters sharing an account and region need distinct names."
  type        = string
  default     = "llm-gateway"
}
