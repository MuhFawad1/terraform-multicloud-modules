# terraform-multicloud-modules: the same secure Kubernetes platform on AWS, Azure and Google Cloud

[![CI](https://github.com/MuhFawad1/terraform-multicloud-modules/actions/workflows/ci.yml/badge.svg)](https://github.com/MuhFawad1/terraform-multicloud-modules/actions/workflows/ci.yml)
![Terraform 1.10+](https://img.shields.io/badge/terraform-1.10%2B-7B42BC)
![AWS provider 6](https://img.shields.io/badge/aws-6.x-FF9900)
![azurerm 5](https://img.shields.io/badge/azurerm-5.x-0078D4)
![google 8](https://img.shields.io/badge/google-8.x-4285F4)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

Terraform modules that build a production Kubernetes cluster on EKS, AKS or GKE. Every
cluster has the identities, secret store and registration that
[gitops-argocd-fleet](https://github.com/MuhFawad1/gitops-argocd-fleet) needs to
install its platform on it. That includes the
[llm-gateway](https://github.com/MuhFawad1/llm-gateway) workload.

There are no static credentials anywhere:

- Pods use workload identity.
- CI uses GitHub OIDC, scoped to one repository and one environment.
- The Argo CD hub uses each cloud's own short-lived credentials.

```mermaid
flowchart LR
    subgraph TF[this repository]
      A[aws-eks-platform]
      Z[azure-aks-platform]
      G[gcp-gke-platform]
      O[github-oidc-aws / -azure / -gcp]
      R[argocd-cluster]
    end
    A & Z & G -->|cluster, identities,<br/>secret store| K[(EKS / AKS / GKE)]
    A & Z & G -->|endpoint, CA,<br/>fleet_labels| R
    R -->|labelled cluster Secret| H[Argo CD hub]
    H -->|ApplicationSets select<br/>cloud=aws/azure/gcp| K
    O -->|keyless deploy identity| CI[GitHub Actions]
    CI -->|terraform apply| TF
```

## What each platform module builds

| | AWS (`aws-eks-platform`) | Azure (`azure-aks-platform`) | Google Cloud (`gcp-gke-platform`) |
|---|---|---|---|
| Network | VPC, private and public subnets per zone, NAT per zone (or one for dev), flow logs | VNet, node subnet, private-endpoint subnet; Azure CNI Overlay | VPC-native subnet with pod and service ranges, Cloud NAT, flow logs |
| API access | private endpoint; public only for listed CIDRs | private cluster; public only for listed CIDRs | private endpoint; public only for listed CIDRs |
| People | access entries, no implicit creator admin | Entra ID + Azure RBAC, local accounts disabled | IAM + RBAC |
| Nodes | managed group, AL2023, IMDSv2 hop limit 1, encrypted gp3 | system pool (critical add-ons only) + workload pool, Azure Linux, ephemeral disks, host encryption | dedicated node service account, shielded nodes, secure boot, GKE metadata server |
| Secrets in etcd | KMS key with rotation | platform-managed encryption | Cloud KMS key, 90-day rotation |
| NetworkPolicy | VPC CNI | Cilium | Dataplane V2 |
| Audit logs | all five control-plane log types, KMS-encrypted | `kube-audit-admin`, `guard` and more, to Log Analytics | API server, controller manager, scheduler |
| External Secrets identity | Pod Identity role: read one secret | federated identity: Key Vault Secrets User on one vault | GSA: `secretAccessor` on one secret |
| Gateway identity | Bedrock invoke on listed models | Azure OpenAI User (optional) | Vertex AI user |
| Gateway secret | Secrets Manager, CMK | Key Vault, RBAC, purge protection, private endpoint only | Secret Manager |
| Argo CD hub access | access entry, cluster admin on this cluster | AKS RBAC Cluster Admin on this cluster | IAM credentials only + RBAC `cluster-admin` on this cluster |

Every module returns the same outputs: `cluster_name`, `cluster_endpoint`,
`cluster_ca_certificate`, `workload_identities`, `secret_store` and `fleet_labels`
([ADR 0001](docs/adr/0001-one-module-per-cloud-same-contract.md)).

## Use it

```hcl
module "platform" {
  source = "github.com/MuhFawad1/terraform-multicloud-modules//modules/aws-eks-platform?ref=v0.1.0"

  name               = "payments-prod-use1"
  environment        = "prod"
  argocd_role_arn    = "arn:aws:iam::111122223333:role/argocd-fleet"
  bedrock_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/anthropic.claude-opus-5-5"]
}

module "registration" {
  source = "github.com/MuhFawad1/terraform-multicloud-modules//modules/argocd-cluster?ref=v0.1.0"

  name         = module.platform.cluster_name
  server       = module.platform.cluster_endpoint
  ca_data      = module.platform.cluster_ca_certificate
  cloud        = module.platform.fleet_labels.cloud
  environment  = module.platform.fleet_labels.env
  aws_role_arn = "arn:aws:iam::111122223333:role/argocd-fleet"
}
```

Complete configurations for each cloud, including the CI identity and the Argo CD
registration: [examples/aws](examples/aws/main.tf), [examples/azure](examples/azure/main.tf),
[examples/gcp](examples/gcp/main.tf).

After `apply`, set the gateway secret's value with the cloud CLI. Terraform never
handles it ([ADR 0003](docs/adr/0003-secret-containers-not-values.md)). On its next
reconcile, the fleet installs the platform on the new cluster.

## How it is tested

No cloud credentials are needed, and none are used in CI
([ADR 0005](docs/adr/0005-what-the-tests-prove.md)):

```bash
make validate   # terraform validate: 7 modules + 3 examples against the real AWS 6, azurerm 5, Google 8 schemas
make test       # terraform test with mocked providers: 31 runs
make lint       # tflint with the AWS, azurerm and Google rulesets
make scan       # Trivy misconfiguration scan; any finding fails
```

Some of the properties the tests pin:

- The API is private unless CIDRs are listed, and `0.0.0.0/0` is rejected on every cloud.
- Workload identities bind exactly `external-secrets/external-secrets` and
  `llm-gateway/llm-gateway`, and trust only this cluster.
- External Secrets can read the gateway secret and nothing else.
- CI trust is one exact `repo:owner/name:environment:<env>` subject; wildcards are
  rejected.
- Nodes cannot read node credentials: IMDSv2 with hop limit 1, or the GKE metadata
  server.
- The Argo CD cluster Secret carries the labels and revision annotation the fleet
  selects on, and the right keyless auth config per cloud.

tflint passes with one documented exception: no `prevent_destroy` on the Key Vault,
because purge protection already makes deletion recoverable. Trivy passes with one
documented exception, AZU-0067. It asks for a disk encryption
set, which does not apply to ephemeral OS disks; host encryption covers those. During
development Trivy also caught a project-wide GKE admin grant. It is now RBAC on one
cluster ([ADR 0002](docs/adr/0002-no-static-credentials.md)).

## Prerequisites

- Cloud APIs and features enabled. GKE: `container`, `cloudkms`, `secretmanager`,
  `aiplatform`. AKS host encryption: the `EncryptionAtHost` feature registered on
  the subscription.
- A network path from CI and from the Argo CD hub to private clusters (self-hosted
  runners in the VPC/VNet, peering or VPN) ([ADR 0004](docs/adr/0004-private-by-default.md)).
- Kubernetes 1.30 or later for the llm-gateway chart's preStop sleep. The defaults use 1.36.

## Design decisions

| ADR | Decision |
|---|---|
| [0001](docs/adr/0001-one-module-per-cloud-same-contract.md) | One module per cloud, with the same contract |
| [0002](docs/adr/0002-no-static-credentials.md) | No static credentials anywhere |
| [0003](docs/adr/0003-secret-containers-not-values.md) | Terraform creates secret containers and access, never secret values |
| [0004](docs/adr/0004-private-by-default.md) | Private by default; public API access only for listed CIDRs |
| [0005](docs/adr/0005-what-the-tests-prove.md) | What the tests prove, and what they do not |
| [0006](docs/adr/0006-cost-aware-defaults.md) | Cost-aware defaults that stay safe for production |

## Layout

```text
modules/aws-eks-platform/      VPC, EKS, KMS, Pod Identity, Secrets Manager
modules/azure-aks-platform/    VNet, AKS, Key Vault + private endpoint, Workload ID
modules/gcp-gke-platform/      VPC, GKE, Cloud KMS, Workload Identity, Secret Manager
modules/github-oidc-{aws,azure,gcp}/   keyless CI identities
modules/argocd-cluster/        cluster Secret on the Argo CD hub
modules/*/tests/               terraform test files (mocked providers)
examples/{aws,azure,gcp}/      complete configurations per cloud
docs/adr/                      design decisions
```

## Roadmap

- A scheduled apply-and-destroy in a sandbox account per cloud, to catch quota, SKU and
  feature-flag problems that mocks cannot.
- GitHub OIDC trust on immutable `repository_id` and `repository_owner_id` claims.
- Karpenter on EKS and node auto-provisioning on AKS as alternatives to fixed node groups.
- AKS etcd encryption with a customer-managed key (KMS v2).
- Private connectivity from the Argo CD hub: PrivateLink, Private Link Service, Private
  Service Connect.

## License

[MIT](LICENSE)
