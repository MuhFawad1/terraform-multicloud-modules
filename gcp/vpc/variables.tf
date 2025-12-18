variable "project_id" {
  description = "The GCP project ID"
  type        = string
}

variable "network_name" {
  description = "Name of the VPC network"
  type        = string
  
  validation {
    condition     = can(regex("^[a-z][-a-z0-9]*[a-z0-9]$", var.network_name))
    error_message = "Network name must start with a letter, contain only lowercase letters, numbers, and hyphens."
  }
}

variable "description" {
  description = "Description of the VPC network"
  type        = string
  default     = "VPC network managed by Terraform"
}

variable "auto_create_subnetworks" {
  description = "Auto create subnetworks (not recommended for production)"
  type        = bool
  default     = false
}

variable "routing_mode" {
  description = "Network routing mode (REGIONAL or GLOBAL)"
  type        = string
  default     = "REGIONAL"
  
  validation {
    condition     = contains(["REGIONAL", "GLOBAL"], var.routing_mode)
    error_message = "Routing mode must be REGIONAL or GLOBAL."
  }
}

variable "subnets" {
  description = "List of subnets to create"
  type = list(object({
    subnet_name           = string
    subnet_ip             = string
    subnet_region         = string
    subnet_private_access = optional(bool, true)
    description           = optional(string, "")
  }))
}

variable "secondary_ranges" {
  description = "Secondary IP ranges for subnets (useful for GKE pods/services)"
  type = map(list(object({
    range_name    = string
    ip_cidr_range = string
  })))
  default = {}
}

variable "firewall_rules" {
  description = "List of firewall rules"
  type = list(object({
    name        = string
    description = optional(string, "")
    direction   = optional(string, "INGRESS")
    priority    = optional(number, 1000)
    ranges      = optional(list(string), [])
    source_tags = optional(list(string), [])
    target_tags = optional(list(string), [])
    
    allow = optional(list(object({
      protocol = string
      ports    = optional(list(string), [])
    })), [])
    
    deny = optional(list(object({
      protocol = string
      ports    = optional(list(string), [])
    })), [])
  }))
  default = []
}

variable "enable_flow_logs" {
  description = "Enable VPC flow logs for all subnets"
  type        = bool
  default     = true
}

variable "flow_logs_interval" {
  description = "Flow logs aggregation interval (INTERVAL_5_SEC, INTERVAL_30_SEC, INTERVAL_1_MIN, INTERVAL_5_MIN, INTERVAL_10_MIN, INTERVAL_15_MIN)"
  type        = string
  default     = "INTERVAL_5_SEC"
}

variable "flow_logs_sampling" {
  description = "Sampling rate for flow logs (0.0 - 1.0)"
  type        = number
  default     = 0.5
  
  validation {
    condition     = var.flow_logs_sampling >= 0.0 && var.flow_logs_sampling <= 1.0
    error_message = "Flow logs sampling must be between 0.0 and 1.0."
  }
}
