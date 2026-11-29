mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = { tenant_id = "00000000-0000-0000-0000-000000000001" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/ci/providers/Microsoft.ManagedIdentity/userAssignedIdentities/deploy"
      principal_id = "22222222-2222-2222-2222-222222222222"
      client_id    = "33333333-3333-3333-3333-333333333333"
    }
  }
}

variables {
  name                = "payments-platform-deploy"
  resource_group_name = "ci"
  location            = "westeurope"
  repository          = "acme/payments-platform"
  environment         = "production"
  role_assignments = [{
    role  = "Contributor"
    scope = "/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg"
  }]
}

run "trusts_one_repository_and_environment_only" {
  assert {
    condition     = azurerm_federated_identity_credential.github.issuer == "https://token.actions.githubusercontent.com" && azurerm_federated_identity_credential.github.subject == "repo:acme/payments-platform:environment:production"
    error_message = "The credential must trust GitHub's issuer for one exact subject."
  }
  assert {
    condition     = azurerm_role_assignment.this["Contributor|/subscriptions/00000000-0000-0000-0000-000000000002/resourceGroups/payments-prod-rg"].principal_id == azurerm_user_assigned_identity.this.principal_id
    error_message = "Roles must be granted to the identity at the listed scope only."
  }
}

run "rejects_wildcard_repositories" {
  command = plan
  variables {
    repository = "acme/*"
  }
  expect_failures = [var.repository]
}
