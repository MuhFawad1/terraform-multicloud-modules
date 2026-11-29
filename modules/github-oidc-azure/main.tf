terraform {
  required_version = ">= 1.10"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0, < 6.0"
    }
  }
}

variable "name" {
  description = "Name of the user-assigned identity GitHub Actions signs in as."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the identity."
  type        = string
}

variable "location" {
  description = "Azure region for the identity."
  type        = string
}

variable "repository" {
  description = "GitHub repository allowed to use the identity, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.repository))
    error_message = "repository must be owner/name, with no wildcards."
  }
}

variable "environment" {
  description = "GitHub environment whose jobs may use the identity."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.environment))
    error_message = "environment must be a single GitHub environment name, with no wildcards."
  }
}

variable "role_assignments" {
  description = "Roles granted to the identity, each at its own scope."
  type = list(object({
    role  = string
    scope = string
  }))
  default = []
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}

data "azurerm_client_config" "current" {}

# A user-assigned identity, not an app registration: no Entra ID directory permissions
# are needed to create it, and it cannot be given a client secret.
resource "azurerm_user_assigned_identity" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_federated_identity_credential" "github" {
  name                      = "github-${var.environment}"
  user_assigned_identity_id = azurerm_user_assigned_identity.this.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "repo:${var.repository}:environment:${var.environment}"
}

resource "azurerm_role_assignment" "this" {
  for_each = { for a in var.role_assignments : "${a.role}|${a.scope}" => a }

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.this.principal_id
  principal_type       = "ServicePrincipal"
}

output "client_id" {
  description = "client-id for azure/login."
  value       = azurerm_user_assigned_identity.this.client_id
}

output "tenant_id" {
  description = "tenant-id for azure/login."
  value       = data.azurerm_client_config.current.tenant_id
}
