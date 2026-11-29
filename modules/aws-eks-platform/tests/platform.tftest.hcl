# Runs without AWS credentials: the provider is mocked, so these tests check what the
# module asks AWS to build, not what AWS does with it.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["eu-west-1a", "eu-west-1b", "eu-west-1c", "eu-west-1d"] }
  }
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0000" }
  }
  mock_resource "aws_eks_cluster" {
    defaults = {
      arn                   = "arn:aws:eks:eu-west-1:111122223333:cluster/payments-prod"
      certificate_authority = [{ data = "LS0tLS1CRUdJTi1DRVJUSUZJQ0FURS0tLS0t" }]
    }
  }
  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 1 }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mock" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mock" }
  }
  mock_resource "aws_secretsmanager_secret" {
    defaults = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:llm-gateway-AbCdEf" }
  }
}

variables {
  name        = "payments-prod"
  environment = "prod"
}

run "defaults_are_private_encrypted_and_zone_redundant" {
  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access == false && aws_eks_cluster.this.vpc_config[0].endpoint_private_access
    error_message = "The Kubernetes API must be private unless CIDRs are listed."
  }
  assert {
    condition     = aws_eks_cluster.this.encryption_config[0].provider[0].key_arn == aws_kms_key.this.arn && aws_kms_key.this.enable_key_rotation
    error_message = "Kubernetes secrets must be encrypted with the module's rotating KMS key."
  }
  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API" && !aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions
    error_message = "Access must go through access entries, without an implicit admin for whoever ran Terraform."
  }
  assert {
    condition     = aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD"
    error_message = "Clusters must not slide into paid extended support."
  }
  assert {
    condition     = length(aws_subnet.private) == 3 && length(aws_nat_gateway.this) == 3
    error_message = "Production defaults: three zones, one NAT gateway each."
  }
  assert {
    condition     = toset(aws_eks_node_group.default.subnet_ids) == toset([for s in aws_subnet.private : s.id])
    error_message = "Nodes must run only in private subnets."
  }
  assert {
    condition     = aws_launch_template.nodes.metadata_options[0].http_tokens == "required" && aws_launch_template.nodes.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "Nodes must require IMDSv2 with a hop limit of 1, so pods cannot read node credentials."
  }
  assert {
    condition     = aws_launch_template.nodes.block_device_mappings[0].ebs[0].encrypted == "true"
    error_message = "Node volumes must be encrypted."
  }
  assert {
    condition     = jsondecode(aws_eks_addon.this["vpc-cni"].configuration_values).enableNetworkPolicy == "true" && contains(keys(aws_eks_addon.this), "eks-pod-identity-agent")
    error_message = "NetworkPolicy enforcement and the Pod Identity agent must be installed."
  }
  assert {
    condition     = aws_cloudwatch_log_group.cluster.kms_key_id == aws_kms_key.this.arn && aws_flow_log.this.traffic_type == "ALL"
    error_message = "Control-plane logs must be encrypted and VPC flow logs must capture all traffic."
  }
}

run "workload_identities_match_the_fleet" {
  assert {
    condition = toset([for a in aws_eks_pod_identity_association.workload : "${a.namespace}/${a.service_account}"]) == toset([
      "external-secrets/external-secrets",
      "llm-gateway/llm-gateway",
    ])
    error_message = "Pod Identity must bind exactly the service accounts the fleet deploys."
  }
  assert {
    condition     = aws_secretsmanager_secret.llm_gateway.name == "llm-gateway" && aws_secretsmanager_secret.llm_gateway.kms_key_id == aws_kms_key.this.arn
    error_message = "The gateway secret must be named as the fleet's ExternalSecret expects, encrypted with the CMK."
  }
  assert {
    condition     = jsondecode(aws_iam_role_policy.external_secrets.policy).Statement[0].Resource == aws_secretsmanager_secret.llm_gateway.arn
    error_message = "External Secrets may read the gateway secret only, not every secret in the account."
  }
  assert {
    condition = alltrue([for r in aws_iam_role.workload :
      jsondecode(r.assume_role_policy).Statement[0].Principal == { Service = "pods.eks.amazonaws.com" } &&
      jsondecode(r.assume_role_policy).Statement[0].Condition.ArnEquals["aws:SourceArn"] == aws_eks_cluster.this.arn
    ])
    error_message = "Workload roles must trust only EKS Pod Identity, and only from this cluster."
  }
  assert {
    condition     = length(aws_iam_role_policy.llm_gateway) == 0 && length(aws_eks_access_entry.argocd) == 0
    error_message = "No Bedrock access and no Argo CD access unless asked for."
  }
}

run "dev_shares_one_nat_gateway_and_opens_the_api_to_listed_cidrs" {
  variables {
    environment             = "dev"
    availability_zone_count = 2
    nat_gateway_per_az      = false
    public_endpoint_cidrs   = ["203.0.113.0/24"]
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(distinct([for r in aws_route.private_nat : r.nat_gateway_id])) == 1
    error_message = "With nat_gateway_per_az = false every zone must route through one NAT gateway."
  }
  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access && toset(aws_eks_cluster.this.vpc_config[0].public_access_cidrs) == toset(["203.0.113.0/24"])
    error_message = "The public endpoint must be limited to the listed CIDRs."
  }
}

run "argocd_hub_and_bedrock_access_when_configured" {
  variables {
    argocd_role_arn    = "arn:aws:iam::444455556666:role/argocd-fleet"
    bedrock_model_arns = ["arn:aws:bedrock:eu-west-1::foundation-model/anthropic.claude-opus-5-5"]
  }

  assert {
    condition     = aws_eks_access_policy_association.argocd[0].principal_arn == "arn:aws:iam::444455556666:role/argocd-fleet"
    error_message = "The Argo CD hub role must get an access entry."
  }
  assert {
    condition     = jsondecode(aws_iam_role_policy.llm_gateway[0].policy).Statement[0].Resource == ["arn:aws:bedrock:eu-west-1::foundation-model/anthropic.claude-opus-5-5"]
    error_message = "The gateway may invoke only the listed models."
  }
}

run "rejects_an_api_open_to_the_internet" {
  command = plan
  variables {
    public_endpoint_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.public_endpoint_cidrs]
}

run "rejects_inconsistent_node_scaling" {
  command = plan
  variables {
    node_scaling = { min = 5, desired = 3, max = 9 }
  }
  expect_failures = [var.node_scaling]
}
