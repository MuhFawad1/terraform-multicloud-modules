mock_provider "kubernetes" {}

variables {
  name         = "payments-prod"
  server       = "https://ABCD1234.gr7.eu-west-1.eks.amazonaws.com"
  ca_data      = "LS0tLS1CRUdJTi1DRVJUSUZJQ0FURS0tLS0t"
  cloud        = "aws"
  environment  = "prod"
  revision     = "v1.4.0"
  aws_role_arn = "arn:aws:iam::444455556666:role/argocd-fleet"
}

run "eks_cluster_secret_matches_the_fleet_contract" {
  assert {
    condition = kubernetes_secret_v1.cluster.metadata[0].labels == tomap({
      "argocd.argoproj.io/secret-type" = "cluster"
      cloud                            = "aws"
      env                              = "prod"
    })
    error_message = "The Secret needs the cluster type label plus the cloud and env labels the ApplicationSets select on."
  }
  assert {
    condition     = kubernetes_secret_v1.cluster.metadata[0].annotations["fleet.gitops/revision"] == "v1.4.0"
    error_message = "The revision annotation pins the fleet revision for this cluster."
  }
  assert {
    condition     = jsondecode(kubernetes_secret_v1.cluster.data["config"]).awsAuthConfig == { clusterName = "payments-prod", roleARN = "arn:aws:iam::444455556666:role/argocd-fleet" }
    error_message = "EKS clusters are reached by assuming the Argo CD role, not with a stored token."
  }
  assert {
    condition     = jsondecode(kubernetes_secret_v1.cluster.data["config"]).tlsClientConfig.insecure == false
    error_message = "TLS verification must stay on."
  }
}

run "gke_uses_argocd_k8s_auth" {
  variables {
    cloud        = "gcp"
    aws_role_arn = null
  }
  assert {
    condition     = jsondecode(kubernetes_secret_v1.cluster.data["config"]).execProviderConfig.args == ["gcp"]
    error_message = "GKE clusters are reached with Google credentials through argocd-k8s-auth."
  }
}

run "aks_uses_workload_identity" {
  variables {
    cloud           = "azure"
    aws_role_arn    = null
    azure_client_id = "33333333-3333-3333-3333-333333333333"
    azure_tenant_id = "00000000-0000-0000-0000-000000000001"
  }
  assert {
    condition     = jsondecode(kubernetes_secret_v1.cluster.data["config"]).execProviderConfig.env.AAD_LOGIN_METHOD == "workloadidentity"
    error_message = "AKS clusters are reached with the hub's Entra workload identity."
  }
}

run "eks_without_a_role_is_refused" {
  command = plan
  variables {
    aws_role_arn = null
  }
  expect_failures = [kubernetes_secret_v1.cluster]
}

run "aks_without_an_identity_is_refused" {
  command = plan
  variables {
    cloud        = "azure"
    aws_role_arn = null
  }
  expect_failures = [kubernetes_secret_v1.cluster]
}
