# ADR 0002: No static credentials anywhere

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

Static keys are the most common way cloud accounts get compromised: access keys in CI
variables, client secrets in Kubernetes Secrets, service-account JSON files in
repositories. They do not expire, and nobody knows who else holds a copy.

## Decision

Every identity is federated, and no module creates a key, secret or password:

| Who | AWS | Azure | Google Cloud |
|---|---|---|---|
| Pods (External Secrets, llm-gateway) | EKS Pod Identity, trust scoped to this cluster's ARN | Entra Workload ID: user-assigned identity + federated credential for one service account | Workload Identity Federation for GKE: one KSA may impersonate one GSA |
| CI (GitHub Actions) | OIDC provider + role, exact `sub` | User-assigned identity + federated credential | Workload identity pool, provider with an attribute condition |
| Argo CD hub | EKS access entry for the hub's role | Azure RBAC role on the cluster | IAM `container.clusterViewer` + RBAC `cluster-admin` on this cluster |
| People | access entries | Entra ID groups, local accounts disabled | IAM + RBAC |

- CI trust is pinned to one repository and one **GitHub environment**
  (`repo:owner/name:environment:production`), never a branch pattern or a wildcard.
  Environments can require reviewers, so a deploy cannot start from an unreviewed
  branch. Validation rules reject `*` in repository and environment names.
- On GKE, project IAM roles apply to every cluster in the project. The hub therefore
  gets only enough IAM to fetch credentials, plus cluster-admin through RBAC on the one
  cluster it manages. Trivy flagged the first version, which granted
  `roles/container.admin`.

## Consequences

- Nothing to rotate, nothing to leak from CI logs or state.
- Trust is precise, so mistakes fail closed: a workflow outside the environment gets
  no token, and a pod with a different service account gets no identity.
- GitHub subject claims use repository names. A renamed or recreated repository with
  the same name would match; hardening to `repository_id` claims is on the roadmap.
