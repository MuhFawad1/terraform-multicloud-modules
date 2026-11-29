mock_provider "google" {
  mock_resource "google_iam_workload_identity_pool" {
    defaults = { name = "projects/123456789012/locations/global/workloadIdentityPools/github-actions" }
  }
  mock_resource "google_service_account" {
    defaults = {
      email  = "deploy@acme-ml-prod.iam.gserviceaccount.com"
      name   = "projects/acme-ml-prod/serviceAccounts/deploy@acme-ml-prod.iam.gserviceaccount.com"
      member = "serviceAccount:deploy@acme-ml-prod.iam.gserviceaccount.com"
    }
  }
}

variables {
  project_id         = "acme-ml-prod"
  service_account_id = "payments-platform-deploy"
  repository         = "acme/payments-platform"
  environment        = "production"
  project_roles      = ["roles/container.admin"]
}

run "trusts_one_repository_and_environment_only" {
  assert {
    condition     = google_iam_workload_identity_pool_provider.github.attribute_condition == "assertion.repository == 'acme/payments-platform' && assertion.environment == 'production'"
    error_message = "The provider must reject tokens from other repositories and environments."
  }
  assert {
    condition     = google_service_account_iam_member.github.member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/github-actions/subject/repo:acme/payments-platform:environment:production"
    error_message = "Only the exact GitHub subject may impersonate the deploy service account."
  }
  assert {
    condition     = google_iam_workload_identity_pool_provider.github.oidc[0].issuer_uri == "https://token.actions.githubusercontent.com"
    error_message = "The pool must federate with GitHub's OIDC issuer."
  }
}

run "rejects_wildcard_environments" {
  command = plan
  variables {
    environment = "prod*"
  }
  expect_failures = [var.environment]
}
