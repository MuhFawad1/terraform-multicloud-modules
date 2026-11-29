data "azurerm_client_config" "current" {}

locals {
  tags = merge(var.tags, {
    "platform.fleet-cluster" = var.name
    "platform.fleet-env"     = var.environment
    "managed-by"             = "terraform"
  })
  private_cluster = length(var.api_server_authorized_cidrs) == 0
}

resource "azurerm_resource_group" "this" {
  name     = "${var.name}-rg"
  location = var.location
  tags     = local.tags
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "${var.name}-logs"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = local.tags
}

resource "azurerm_virtual_network" "this" {
  name                = "${var.name}-vnet"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = [var.vnet_cidr]
  tags                = local.tags
}

# Nodes only: with Azure CNI Overlay, pods take addresses from pod_cidr, not the VNet.
resource "azurerm_subnet" "nodes" {
  name                 = "nodes"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [cidrsubnet(var.vnet_cidr, 4, 0)]
}

resource "azurerm_subnet" "endpoints" {
  name                 = "private-endpoints"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [cidrsubnet(var.vnet_cidr, 8, 240)]
}

# A disk encryption set (customer-managed key) applies to managed OS disks. These pools
# use ephemeral OS disks on the VM's local storage, which host encryption covers.
#trivy:ignore:AZU-0067
resource "azurerm_kubernetes_cluster" "this" {
  name                = var.name
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  node_resource_group = "${var.name}-nodes-rg"
  dns_prefix          = var.name
  kubernetes_version  = var.kubernetes_version

  # The uptime SLA (Standard tier) is worth paying for in production only.
  sku_tier                  = var.environment == "prod" ? "Standard" : "Free"
  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  # Workload identity for pods; Entra ID with Azure RBAC for people; no local admin.
  oidc_issuer_enabled               = true
  workload_identity_enabled         = true
  local_account_disabled            = true
  role_based_access_control_enabled = true
  azure_policy_enabled              = true

  azure_active_directory_role_based_access_control {
    tenant_id              = data.azurerm_client_config.current.tenant_id
    azure_rbac_enabled     = true
    admin_group_object_ids = var.admin_group_object_ids
  }

  private_cluster_enabled = local.private_cluster

  dynamic "api_server_access_profile" {
    for_each = local.private_cluster ? [] : [1]
    content {
      authorized_ip_ranges = var.api_server_authorized_cidrs
    }
  }

  # System pool for critical add-ons only; workloads go to the "workloads" pool.
  default_node_pool {
    name                         = "system"
    vm_size                      = var.system_node_size
    vnet_subnet_id               = azurerm_subnet.nodes.id
    zones                        = var.zones
    only_critical_addons_enabled = true
    auto_scaling_enabled         = true
    min_count                    = length(var.zones)
    max_count                    = 2 * length(var.zones)
    os_sku                       = "AzureLinux"
    os_disk_type                 = "Ephemeral"
    os_disk_size_gb              = 100
    host_encryption_enabled      = true
    temporary_name_for_rotation  = "systemtmp"

    upgrade_settings {
      max_surge = "33%"
    }
  }

  identity {
    type = "SystemAssigned"
  }

  # Node pools are declared here and scaled by the cluster autoscaler, rather than
  # provisioned on demand by node auto-provisioning.
  node_provisioning_profile {
    mode = "Manual"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    pod_cidr            = var.pod_cidr
    load_balancer_sku   = "standard"
  }

  oms_agent {
    log_analytics_workspace_id      = azurerm_log_analytics_workspace.this.id
    msi_auth_for_monitoring_enabled = true
  }

  tags = local.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "workloads" {
  name                    = "workloads"
  kubernetes_cluster_id   = azurerm_kubernetes_cluster.this.id
  mode                    = "User"
  vm_size                 = var.user_node_size
  vnet_subnet_id          = azurerm_subnet.nodes.id
  zones                   = var.zones
  auto_scaling_enabled    = true
  min_count               = var.user_node_scaling.min
  max_count               = var.user_node_scaling.max
  os_sku                  = "AzureLinux"
  os_disk_type            = "Ephemeral"
  os_disk_size_gb         = 100
  host_encryption_enabled = true

  upgrade_settings {
    max_surge = "33%"
  }

  tags = local.tags
}

# Control-plane audit logs, the AKS counterpart of EKS control-plane logging.
resource "azurerm_monitor_diagnostic_setting" "aks" {
  name                       = "control-plane"
  target_resource_id         = azurerm_kubernetes_cluster.this.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  dynamic "enabled_log" {
    for_each = toset(["kube-apiserver", "kube-audit-admin", "kube-controller-manager", "guard"])
    content {
      category = enabled_log.value
    }
  }
}

# Argo CD on the hub cluster manages this cluster with its own Entra identity (fleet ADR 0001).
resource "azurerm_role_assignment" "argocd" {
  count = var.argocd_principal_id == null ? 0 : 1

  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = var.argocd_principal_id
}
