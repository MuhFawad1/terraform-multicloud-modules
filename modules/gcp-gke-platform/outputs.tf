output "cluster_name" {
  description = "GKE cluster name."
  value       = google_container_cluster.this.name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint (the private endpoint when no CIDRs are authorized)."
  value       = "https://${google_container_cluster.this.endpoint}"
}

output "cluster_ca_certificate" {
  description = "Base64-encoded cluster CA certificate."
  value       = one(google_container_cluster.this.master_auth[*].cluster_ca_certificate)
}

output "workload_identities" {
  description = "Google service account email per fleet workload, for the iam.gke.io/gcp-service-account annotations."
  value       = { for k, sa in google_service_account.workload : k => sa.email }
}

output "secret_store" {
  description = "Where External Secrets reads the gateway secret: the fleet's ClusterSecretStore settings."
  value = {
    provider    = "gcpsm"
    project_id  = var.project_id
    secret_name = google_secret_manager_secret.llm_gateway.secret_id
  }
}

output "fleet_labels" {
  description = "Labels for the Argo CD cluster Secret (gitops-argocd-fleet ADR 0001)."
  value       = { cloud = "gcp", env = var.environment }
}

output "argocd_cluster_role_binding" {
  description = "ClusterRoleBinding giving the Argo CD hub cluster-admin on this cluster only. Null without argocd_service_account."
  value = var.argocd_service_account == null ? null : {
    name    = "argocd-fleet-cluster-admin"
    role    = "cluster-admin"
    subject = var.argocd_service_account
  }
}
