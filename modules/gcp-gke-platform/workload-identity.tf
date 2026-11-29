# Identities for the two workloads the fleet runs on every cluster. Each Kubernetes
# service account impersonates a Google service account through Workload Identity
# Federation for GKE; the fleet's values-gcp.yaml files carry the emails as
# iam.gke.io/gcp-service-account annotations.
#   external-secrets/external-secrets  reads the llm-gateway secret
#   llm-gateway/llm-gateway            calls Claude on Vertex AI

locals {
  workloads = {
    external-secrets = { namespace = "external-secrets", service_account = "external-secrets", account_id = "${var.name}-eso" }
    llm-gateway      = { namespace = "llm-gateway", service_account = "llm-gateway", account_id = "${var.name}-gateway" }
  }
}

resource "google_service_account" "workload" {
  for_each = local.workloads

  project      = var.project_id
  account_id   = each.value.account_id
  display_name = "${var.name} ${each.key}"
}

resource "google_service_account_iam_member" "workload_identity" {
  for_each = local.workloads

  service_account_id = google_service_account.workload[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${each.value.namespace}/${each.value.service_account}]"
}

# Terraform creates the secret, never its value: an operator adds a version with
# `gcloud secrets versions add llm-gateway`, so the value never enters state.
resource "google_secret_manager_secret" "llm_gateway" {
  project   = var.project_id
  secret_id = var.gateway_secret_name
  labels    = local.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_iam_member" "external_secrets" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.llm_gateway.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.workload["external-secrets"].member
}

resource "google_project_iam_member" "llm_gateway_vertex" {
  count = var.vertex_ai_enabled ? 1 : 0

  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = google_service_account.workload["llm-gateway"].member
}
