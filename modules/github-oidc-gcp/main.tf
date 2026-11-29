terraform {
  required_version = ">= 1.10"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0, < 9.0"
    }
  }
}

variable "project_id" {
  description = "Project for the workload identity pool and the deploy service account."
  type        = string
}

variable "pool_id" {
  description = "Workload identity pool ID."
  type        = string
  default     = "github-actions"
}

variable "service_account_id" {
  description = "Account ID of the deploy service account GitHub Actions impersonates."
  type        = string
}

variable "repository" {
  description = "GitHub repository allowed to impersonate the service account, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.repository))
    error_message = "repository must be owner/name, with no wildcards."
  }
}

variable "environment" {
  description = "GitHub environment whose jobs may impersonate the service account."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.environment))
    error_message = "environment must be a single GitHub environment name, with no wildcards."
  }
}

variable "project_roles" {
  description = "Project roles granted to the deploy service account."
  type        = list(string)
  default     = []
}

resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = var.pool_id
  display_name              = "GitHub Actions"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub Actions"

  attribute_mapping = {
    "google.subject"         = "assertion.sub"
    "attribute.repository"   = "assertion.repository"
    "attribute.environment"  = "assertion.environment"
    "attribute.workflow_ref" = "assertion.job_workflow_ref"
  }
  # Tokens from any other repository are rejected before any IAM binding is evaluated.
  attribute_condition = "assertion.repository == '${var.repository}' && assertion.environment == '${var.environment}'"

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "deploy" {
  project      = var.project_id
  account_id   = var.service_account_id
  display_name = "GitHub Actions deploy (${var.repository}, ${var.environment})"
}

resource "google_service_account_iam_member" "github" {
  service_account_id = google_service_account.deploy.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/subject/repo:${var.repository}:environment:${var.environment}"
}

resource "google_project_iam_member" "deploy" {
  for_each = toset(var.project_roles)

  project = var.project_id
  role    = each.value
  member  = google_service_account.deploy.member
}

output "workload_identity_provider" {
  description = "workload_identity_provider for google-github-actions/auth."
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "service_account" {
  description = "service_account for google-github-actions/auth."
  value       = google_service_account.deploy.email
}
