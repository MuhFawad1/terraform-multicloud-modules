# Runs without Azure credentials: the provider is mocked, so these tests check what the
# module asks Azure to build, not what Azure does with it.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      subscription_id = "00000000-0000-0000-0000-000000000002"
    }
  }
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.Network/virtualNetworks/payments-prod-vnet" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.Network/virtualNetworks/payments-prod-vnet/subnets/nodes" }
  }
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.OperationalInsights/workspaces/payments-prod-logs" }
  }
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id              = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.ContainerService/managedClusters/payments-prod"
      oidc_issuer_url = "https://westeurope.oic.prod-aks.azure.com/00000000-0000-0000-0000-000000000001/11111111-1111-1111-1111-111111111111/"
      private_fqdn    = "payments-prod-abc123.privatelink.westeurope.azmk8s.io"
      fqdn            = "payments-prod-abc123.hcp.westeurope.azmk8s.io"
      kube_config     = [{ cluster_ca_certificate = "LS0tLS1CRUdJTi1DRVJUSUZJQ0FURS0tLS0t" }]
    }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.ManagedIdentity/userAssignedIdentities/mock"
      principal_id = "22222222-2222-2222-2222-222222222222"
      client_id    = "33333333-3333-3333-3333-333333333333"
    }
  }
  mock_resource "azurerm_key_vault" {
    defaults = {
      id        = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.KeyVault/vaults/payments-prod-kv-abc123"
      vault_uri = "https://payments-prod-kv-abc123.vault.azure.net/"
    }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net" }
  }
}

variables {
  name        = "payments-prod"
  environment = "prod"
  location    = "westeurope"
}

run "defaults_are_private_entra_only_and_zone_redundant" {
  assert {
    condition     = azurerm_kubernetes_cluster.this.private_cluster_enabled && length(azurerm_kubernetes_cluster.this.api_server_access_profile) == 0
    error_message = "Without authorized CIDRs the cluster must be private."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.local_account_disabled && azurerm_kubernetes_cluster.this.azure_active_directory_role_based_access_control[0].azure_rbac_enabled
    error_message = "People must authenticate with Entra ID and Azure RBAC; no local admin account."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.oidc_issuer_enabled && azurerm_kubernetes_cluster.this.workload_identity_enabled
    error_message = "Workload identity needs the OIDC issuer and the webhook."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.default_node_pool[0].only_critical_addons_enabled && azurerm_kubernetes_cluster.this.default_node_pool[0].host_encryption_enabled
    error_message = "The system pool must run critical add-ons only, with host encryption."
  }
  assert {
    condition     = length(azurerm_kubernetes_cluster.this.default_node_pool[0].zones) == 3 && length(azurerm_kubernetes_cluster_node_pool.workloads.zones) == 3
    error_message = "Both node pools must span three zones."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.network_profile[0].network_plugin_mode == "overlay" && azurerm_kubernetes_cluster.this.network_profile[0].network_policy == "cilium"
    error_message = "Azure CNI Overlay with Cilium network policy enforcement."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.sku_tier == "Standard" && azurerm_kubernetes_cluster.this.automatic_upgrade_channel == "patch"
    error_message = "Production clusters get the uptime SLA and automatic patch upgrades."
  }
  assert {
    condition     = contains([for l in azurerm_monitor_diagnostic_setting.aks.enabled_log : l.category], "kube-audit-admin")
    error_message = "Control-plane audit logs must be collected."
  }
}

run "key_vault_is_private_and_rbac_only" {
  assert {
    condition     = azurerm_key_vault.this.rbac_authorization_enabled && azurerm_key_vault.this.purge_protection_enabled && !azurerm_key_vault.this.public_network_access_enabled
    error_message = "The vault must use RBAC, purge protection and no public network access."
  }
  assert {
    condition     = azurerm_private_endpoint.key_vault.private_service_connection[0].subresource_names == tolist(["vault"])
    error_message = "The vault must be reachable through a private endpoint in the cluster's VNet."
  }
  assert {
    condition     = length(azurerm_key_vault.this.name) <= 24 && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", azurerm_key_vault.this.name))
    error_message = "Key Vault names must be valid: at most 24 characters, no consecutive hyphens."
  }
}

run "workload_identities_match_the_fleet" {
  assert {
    condition = toset([for c in azurerm_federated_identity_credential.workload : c.subject]) == toset([
      "system:serviceaccount:external-secrets:external-secrets",
      "system:serviceaccount:llm-gateway:llm-gateway",
    ])
    error_message = "Federated credentials must match the service accounts the fleet deploys."
  }
  assert {
    condition     = alltrue([for c in azurerm_federated_identity_credential.workload : c.issuer == azurerm_kubernetes_cluster.this.oidc_issuer_url])
    error_message = "Federated credentials must trust this cluster's issuer only."
  }
  assert {
    condition     = azurerm_role_assignment.external_secrets.role_definition_name == "Key Vault Secrets User" && azurerm_role_assignment.external_secrets.scope == azurerm_key_vault.this.id
    error_message = "External Secrets may read secrets in this vault only, and not manage them."
  }
  assert {
    condition     = length(azurerm_role_assignment.llm_gateway_openai) == 0 && length(azurerm_role_assignment.argocd) == 0
    error_message = "No Azure OpenAI and no Argo CD access unless asked for."
  }
}

run "dev_has_a_public_api_for_listed_cidrs_and_no_sla" {
  variables {
    name                        = "payments-dev-with-a-long-name"
    environment                 = "dev"
    api_server_authorized_cidrs = ["203.0.113.0/24"]
  }

  assert {
    condition     = !azurerm_kubernetes_cluster.this.private_cluster_enabled && toset(azurerm_kubernetes_cluster.this.api_server_access_profile[0].authorized_ip_ranges) == toset(["203.0.113.0/24"])
    error_message = "A public API must be limited to the listed CIDRs."
  }
  assert {
    condition     = azurerm_kubernetes_cluster.this.sku_tier == "Free"
    error_message = "Non-production clusters skip the paid uptime SLA."
  }
  assert {
    condition     = length(azurerm_key_vault.this.name) <= 24 && !strcontains(azurerm_key_vault.this.name, "--")
    error_message = "Long cluster names must still give a valid Key Vault name."
  }
}

run "argocd_and_openai_access_when_configured" {
  variables {
    argocd_principal_id = "44444444-4444-4444-4444-444444444444"
    openai_account_id   = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/ai/providers/Microsoft.CognitiveServices/accounts/acme-ai"
  }

  assert {
    condition     = azurerm_role_assignment.argocd[0].role_definition_name == "Azure Kubernetes Service RBAC Cluster Admin"
    error_message = "The Argo CD hub identity must get cluster admin through Azure RBAC."
  }
  assert {
    condition     = azurerm_role_assignment.llm_gateway_openai[0].role_definition_name == "Cognitive Services OpenAI User"
    error_message = "The gateway may only call the model API, not manage the account."
  }
}

run "rejects_an_api_open_to_the_internet" {
  command = plan
  variables {
    api_server_authorized_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.api_server_authorized_cidrs]
}
