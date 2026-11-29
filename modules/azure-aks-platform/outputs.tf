output "cluster_name" {
  description = "AKS cluster name."
  value       = azurerm_kubernetes_cluster.this.name
}

output "cluster_id" {
  description = "AKS resource ID."
  value       = azurerm_kubernetes_cluster.this.id
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint (the private FQDN for a private cluster)."
  value       = "https://${local.private_cluster ? azurerm_kubernetes_cluster.this.private_fqdn : azurerm_kubernetes_cluster.this.fqdn}:443"
}

output "cluster_ca_certificate" {
  description = "Base64-encoded cluster CA certificate."
  value       = azurerm_kubernetes_cluster.this.kube_config[0].cluster_ca_certificate
  sensitive   = true
}

output "oidc_issuer_url" {
  description = "OIDC issuer for workload identity federation."
  value       = azurerm_kubernetes_cluster.this.oidc_issuer_url
}

output "workload_identities" {
  description = "Client ID per fleet workload, for the azure.workload.identity/client-id annotations."
  value       = { for k, i in azurerm_user_assigned_identity.workload : k => i.client_id }
}

output "secret_store" {
  description = "Where External Secrets reads the gateway secret: the fleet's ClusterSecretStore settings."
  value = {
    provider    = "azurekv"
    vault_url   = azurerm_key_vault.this.vault_uri
    secret_name = "llm-gateway"
  }
}

output "fleet_labels" {
  description = "Labels for the Argo CD cluster Secret (gitops-argocd-fleet ADR 0001)."
  value       = { cloud = "azure", env = var.environment }
}
