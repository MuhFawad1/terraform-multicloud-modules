# Identities for the two workloads the fleet runs on every cluster, federated with
# their Kubernetes service accounts through the cluster's OIDC issuer (Entra Workload
# ID). The fleet's values-azure.yaml files carry the client IDs as annotations.
#   external-secrets/external-secrets  reads the llm-gateway secret from Key Vault
#   llm-gateway/llm-gateway            calls Azure OpenAI when openai_account_id is set

locals {
  workloads = {
    external-secrets = { namespace = "external-secrets", service_account = "external-secrets" }
    llm-gateway      = { namespace = "llm-gateway", service_account = "llm-gateway" }
  }
  # Key Vault names are global, 3-24 characters, with no consecutive hyphens.
  key_vault_name = "${trimsuffix(substr(var.name, 0, 14), "-")}-kv-${substr(sha1("${data.azurerm_client_config.current.subscription_id}/${var.name}"), 0, 6)}"
}

resource "azurerm_user_assigned_identity" "workload" {
  for_each = local.workloads

  name                = "${var.name}-${each.key}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "workload" {
  for_each = local.workloads

  name                      = "${var.name}-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.workload[each.key].id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.this.oidc_issuer_url
  subject                   = "system:serviceaccount:${each.value.namespace}:${each.value.service_account}"
}

# RBAC-mode vault, reachable only through a private endpoint in the cluster's VNet.
# Terraform creates the vault and its access, never the secret value: an operator sets
# it with `az keyvault secret set --name llm-gateway`, so it never enters state.
# No prevent_destroy: purge protection with 90-day soft delete already keeps a deleted
# vault and its secrets recoverable, and prevent_destroy would block tearing down dev
# environments.
# tflint-ignore: azurerm_resources_missing_prevent_destroy
resource "azurerm_key_vault" "this" {
  name                          = local.key_vault_name
  location                      = azurerm_resource_group.this.location
  resource_group_name           = azurerm_resource_group.this.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = 90
  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
    bypass         = "None"
  }

  tags = local.tags
}

resource "azurerm_private_dns_zone" "key_vault" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "key_vault" {
  name                = "${var.name}-vnet"
  private_dns_zone_id = azurerm_private_dns_zone.key_vault.id
  virtual_network_id  = azurerm_virtual_network.this.id
  tags                = local.tags
}

resource "azurerm_private_endpoint" "key_vault" {
  name                = "${local.key_vault_name}-pe"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = azurerm_subnet.endpoints.id

  private_service_connection {
    name                           = "vault"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "vault"
    private_dns_zone_ids = [azurerm_private_dns_zone.key_vault.id]
  }

  tags = local.tags
}

resource "azurerm_role_assignment" "external_secrets" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.workload["external-secrets"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "llm_gateway_openai" {
  count = var.openai_account_id == null ? 0 : 1

  scope                = var.openai_account_id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = azurerm_user_assigned_identity.workload["llm-gateway"].principal_id
  principal_type       = "ServicePrincipal"
}
