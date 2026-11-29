# Identities for the two workloads the fleet runs on every cluster, bound to their
# Kubernetes service accounts with EKS Pod Identity (no annotations, no static keys):
#   external-secrets/external-secrets  reads the llm-gateway secret
#   llm-gateway/llm-gateway            invokes Claude on Bedrock

locals {
  workloads = {
    external-secrets = { namespace = "external-secrets", service_account = "external-secrets" }
    llm-gateway      = { namespace = "llm-gateway", service_account = "llm-gateway" }
  }
}

# Terraform creates the secret, never its value: the value is set out of band
# (aws secretsmanager put-secret-value) so it never enters Terraform state.
resource "aws_secretsmanager_secret" "llm_gateway" {
  name        = var.gateway_secret_name
  description = "JSON object of environment variables for llm-gateway, read by External Secrets."
  kms_key_id  = aws_kms_key.this.arn
  tags        = local.tags
}

resource "aws_iam_role" "workload" {
  for_each = local.workloads

  name = "${var.name}-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        ArnEquals    = { "aws:SourceArn" = aws_eks_cluster.this.arn }
      }
    }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy" "external_secrets" {
  name = "read-llm-gateway-secret"
  role = aws_iam_role.workload["external-secrets"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        Resource = aws_secretsmanager_secret.llm_gateway.arn
      },
      {
        Effect    = "Allow"
        Action    = "kms:Decrypt"
        Resource  = aws_kms_key.this.arn
        Condition = { StringEquals = { "kms:ViaService" = "secretsmanager.${data.aws_region.current.region}.amazonaws.com" } }
      },
    ]
  })
}

resource "aws_iam_role_policy" "llm_gateway" {
  count = length(var.bedrock_model_arns) > 0 ? 1 : 0

  name = "invoke-bedrock-models"
  role = aws_iam_role.workload["llm-gateway"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
      Resource = var.bedrock_model_arns
    }]
  })
}

resource "aws_eks_pod_identity_association" "workload" {
  for_each = local.workloads

  cluster_name    = aws_eks_cluster.this.name
  namespace       = each.value.namespace
  service_account = each.value.service_account
  role_arn        = aws_iam_role.workload[each.key].arn
  tags            = local.tags

  depends_on = [aws_eks_addon.this]
}
