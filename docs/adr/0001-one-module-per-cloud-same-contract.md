# ADR 0001: One module per cloud, with the same contract

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

The same platform ([gitops-argocd-fleet](https://github.com/MuhFawad1/gitops-argocd-fleet))
runs on EKS, AKS and GKE. A single "any cloud" Kubernetes module would have to hide
real differences behind flags: Pod Identity versus federated credentials versus
service-account impersonation, Key Vault private endpoints, GKE secondary ranges. It
would end up as a lowest common denominator that is hard to review on any one cloud.

## Decision

- Three platform modules (`aws-eks-platform`, `azure-aks-platform`,
  `gcp-gke-platform`), each written in its cloud's own terms.
- They share a contract instead of an implementation:

  | | Inputs | Outputs |
  |---|---|---|
  | Every module | `name`, `environment`, network ranges, API-access CIDRs, node sizing, Argo CD hub identity | `cluster_name`, `cluster_endpoint`, `cluster_ca_certificate`, `workload_identities`, `secret_store`, `fleet_labels` |

- Each module creates the identities and secret store the fleet's workloads expect:
  `external-secrets/external-secrets` and `llm-gateway/llm-gateway`, and a secret named
  `llm-gateway`. Tests pin those names.
- `argocd-cluster` is cloud-agnostic and takes the shared outputs, so registering a
  cluster looks the same on every cloud.

## Consequences

- A reviewer who knows one cloud can review that module without reading the others.
- Adding a feature on all clouds means three changes. The shared contract and the
  per-module tests make it obvious when one cloud falls behind.
- The fleet's per-cloud values files take their client IDs, emails and vault names
  from these outputs.
