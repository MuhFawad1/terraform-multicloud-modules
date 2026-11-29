mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/deploy" }
  }
}

variables {
  role_name   = "payments-platform-deploy"
  repository  = "acme/payments-platform"
  environment = "production"
  policy_arns = ["arn:aws:iam::aws:policy/PowerUserAccess"]
}

run "trusts_one_repository_and_environment_only" {
  assert {
    condition = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals == {
      "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
      "token.actions.githubusercontent.com:sub" = "repo:acme/payments-platform:environment:production"
    }
    error_message = "The trust policy must pin the audience and an exact subject (no StringLike wildcards)."
  }
  assert {
    condition     = aws_iam_openid_connect_provider.github[0].url == "https://token.actions.githubusercontent.com"
    error_message = "The role must federate with GitHub's OIDC issuer."
  }
  assert {
    condition     = length(aws_iam_role_policy_attachment.this) == 1
    error_message = "Only the listed policies are attached."
  }
}

run "reuses_an_existing_provider" {
  variables {
    create_oidc_provider = false
    oidc_provider_arn    = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
  }
  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "No second provider may be created for the same URL."
  }
}

run "refuses_a_missing_provider" {
  command = plan
  variables {
    create_oidc_provider = false
  }
  expect_failures = [aws_iam_role.this]
}

run "rejects_wildcard_environments" {
  command = plan
  variables {
    environment = "*"
  }
  expect_failures = [var.environment]
}
