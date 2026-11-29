output "cluster_name" {
  description = "EKS cluster name."
  value       = aws_eks_cluster.this.name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = aws_eks_cluster.this.endpoint
}

output "cluster_ca_certificate" {
  description = "Base64-encoded cluster CA certificate."
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "Private subnet IDs, one per availability zone."
  value       = [for s in aws_subnet.private : s.id]
}

output "workload_identities" {
  description = "IAM role ARN per fleet workload (bound by EKS Pod Identity)."
  value       = { for k, r in aws_iam_role.workload : k => r.arn }
}

output "secret_store" {
  description = "Where External Secrets reads the gateway secret: the fleet's ClusterSecretStore settings."
  value = {
    provider    = "aws"
    service     = "SecretsManager"
    region      = data.aws_region.current.region
    secret_name = aws_secretsmanager_secret.llm_gateway.name
  }
}

output "fleet_labels" {
  description = "Labels for the Argo CD cluster Secret (gitops-argocd-fleet ADR 0001)."
  value       = { cloud = "aws", env = var.environment }
}

output "kms_key_arn" {
  description = "Customer-managed KMS key for secrets, volumes and logs."
  value       = aws_kms_key.this.arn
}
