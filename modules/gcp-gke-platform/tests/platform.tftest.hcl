# Runs without Google Cloud credentials: the provider is mocked, so these tests check
# what the module asks Google Cloud to build, not what it does with it.

mock_provider "google" {
  mock_data "google_project" {
    defaults = { number = "123456789012" }
  }
  mock_resource "google_compute_network" {
    defaults = { id = "projects/acme-ml-prod/global/networks/payments-prod" }
  }
  mock_resource "google_compute_subnetwork" {
    defaults = { id = "projects/acme-ml-prod/regions/europe-west2/subnetworks/payments-prod-nodes" }
  }
  mock_resource "google_kms_key_ring" {
    defaults = { id = "projects/acme-ml-prod/locations/europe-west2/keyRings/payments-prod" }
  }
  mock_resource "google_kms_crypto_key" {
    defaults = { id = "projects/acme-ml-prod/locations/europe-west2/keyRings/payments-prod/cryptoKeys/gke-secrets" }
  }
  mock_resource "google_service_account" {
    defaults = {
      email  = "mock@acme-ml-prod.iam.gserviceaccount.com"
      name   = "projects/acme-ml-prod/serviceAccounts/mock@acme-ml-prod.iam.gserviceaccount.com"
      member = "serviceAccount:mock@acme-ml-prod.iam.gserviceaccount.com"
    }
  }
  mock_resource "google_container_cluster" {
    defaults = {
      id          = "projects/acme-ml-prod/locations/europe-west2/clusters/payments-prod"
      endpoint    = "172.16.0.2"
      master_auth = [{ cluster_ca_certificate = "LS0tLS1CRUdJTi1DRVJUSUZJQ0FURS0tLS0t" }]
    }
  }
}

variables {
  name        = "payments-prod"
  environment = "prod"
  project_id  = "acme-ml-prod"
  region      = "europe-west2"
}

run "defaults_are_private_and_hardened" {
  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_nodes && google_container_cluster.this.private_cluster_config[0].enable_private_endpoint
    error_message = "Without authorized CIDRs, nodes and the control-plane endpoint must both be private."
  }
  assert {
    condition     = google_container_cluster.this.workload_identity_config[0].workload_pool == "acme-ml-prod.svc.id.goog"
    error_message = "Workload Identity Federation for GKE must be on."
  }
  assert {
    condition     = google_container_cluster.this.database_encryption[0].state == "ENCRYPTED" && google_container_cluster.this.database_encryption[0].key_name == google_kms_crypto_key.secrets.id
    error_message = "Kubernetes secrets must be encrypted with the module's KMS key."
  }
  assert {
    condition     = google_kms_crypto_key.secrets.rotation_period == "7776000s"
    error_message = "The secrets key must rotate every 90 days."
  }
  assert {
    condition     = google_container_cluster.this.datapath_provider == "ADVANCED_DATAPATH" && google_container_cluster.this.enable_shielded_nodes
    error_message = "Dataplane V2 (NetworkPolicy enforcement) and shielded nodes."
  }
  assert {
    condition     = google_container_cluster.this.release_channel[0].channel == "REGULAR" && google_container_cluster.this.deletion_protection
    error_message = "Release-channel upgrades, and deletion protection by default."
  }
  assert {
    condition     = google_container_node_pool.workloads.node_config[0].workload_metadata_config[0].mode == "GKE_METADATA"
    error_message = "Pods must get the GKE metadata server, not the node's credentials."
  }
  assert {
    condition     = google_container_node_pool.workloads.node_config[0].shielded_instance_config[0].enable_secure_boot && google_container_node_pool.workloads.node_config[0].metadata["disable-legacy-endpoints"] == "true"
    error_message = "Nodes need secure boot and no legacy metadata endpoints."
  }
  assert {
    condition     = google_container_node_pool.workloads.node_config[0].service_account == google_service_account.nodes.email && google_service_account.nodes.account_id == "payments-prod-nodes"
    error_message = "Nodes must run as the dedicated node service account, not the default compute account."
  }
  assert {
    condition     = length(setintersection(keys(google_project_iam_member.nodes), ["roles/editor", "roles/owner"])) == 0
    error_message = "The node service account must not hold basic roles."
  }
  assert {
    condition     = google_compute_router_nat.this.source_subnetwork_ip_ranges_to_nat == "ALL_SUBNETWORKS_ALL_IP_RANGES" && google_compute_subnetwork.nodes.private_ip_google_access
    error_message = "Private nodes need Cloud NAT for egress and Private Google Access for Google APIs."
  }
}

run "workload_identities_match_the_fleet" {
  assert {
    condition = toset([for m in google_service_account_iam_member.workload_identity : m.member]) == toset([
      "serviceAccount:acme-ml-prod.svc.id.goog[external-secrets/external-secrets]",
      "serviceAccount:acme-ml-prod.svc.id.goog[llm-gateway/llm-gateway]",
    ])
    error_message = "Workload identity bindings must match the service accounts the fleet deploys."
  }
  assert {
    condition     = alltrue([for m in google_service_account_iam_member.workload_identity : m.role == "roles/iam.workloadIdentityUser"])
    error_message = "Kubernetes service accounts may only impersonate, not administer, their Google service accounts."
  }
  assert {
    condition     = google_secret_manager_secret.llm_gateway.secret_id == "llm-gateway" && google_secret_manager_secret_iam_member.external_secrets.role == "roles/secretmanager.secretAccessor"
    error_message = "External Secrets may read the gateway secret only, at the secret level rather than the project."
  }
  assert {
    condition     = google_project_iam_member.llm_gateway_vertex[0].role == "roles/aiplatform.user" && length(google_project_iam_member.argocd) == 0
    error_message = "The gateway gets Vertex AI access; Argo CD gets nothing unless asked for."
  }
}

run "public_endpoint_only_for_listed_cidrs" {
  variables {
    environment             = "dev"
    master_authorized_cidrs = ["203.0.113.0/24"]
    deletion_protection     = false
    vertex_ai_enabled       = false
  }

  assert {
    condition     = !google_container_cluster.this.private_cluster_config[0].enable_private_endpoint && google_container_cluster.this.private_cluster_config[0].enable_private_nodes
    error_message = "Authorized CIDRs open the endpoint, but nodes stay private."
  }
  assert {
    condition     = toset([for b in google_container_cluster.this.master_authorized_networks_config[0].cidr_blocks : b.cidr_block]) == toset(["203.0.113.0/24"])
    error_message = "The public endpoint must be limited to the listed CIDRs."
  }
  assert {
    condition     = length(google_project_iam_member.llm_gateway_vertex) == 0
    error_message = "vertex_ai_enabled = false must remove the gateway's Vertex AI role."
  }
}

run "argocd_hub_access_when_configured" {
  variables {
    argocd_service_account = "argocd-fleet@acme-platform-prod.iam.gserviceaccount.com"
  }

  assert {
    condition     = google_project_iam_member.argocd[0].member == "serviceAccount:argocd-fleet@acme-platform-prod.iam.gserviceaccount.com" && google_project_iam_member.argocd[0].role == "roles/container.clusterViewer"
    error_message = "Project IAM must only let the hub fetch credentials, since GKE IAM roles span every cluster in the project."
  }
  assert {
    condition     = output.argocd_cluster_role_binding.subject == "argocd-fleet@acme-platform-prod.iam.gserviceaccount.com" && output.argocd_cluster_role_binding.role == "cluster-admin"
    error_message = "Cluster-admin for the hub must come from RBAC on this cluster."
  }
}

run "rejects_an_api_open_to_the_internet" {
  command = plan
  variables {
    master_authorized_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.master_authorized_cidrs]
}

run "rejects_names_too_long_for_service_account_ids" {
  command = plan
  variables {
    name = "payments-production-europe"
  }
  expect_failures = [var.name]
}
