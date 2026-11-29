# ADR 0003: Terraform creates secret containers and access, never secret values

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

Anything Terraform writes ends up in state, in plain text, readable by everyone who can
read the state bucket. A secret value passed through a variable also lands in plan
output and CI logs.

## Decision

- The modules create where the secret lives and who may read it:
  - AWS: a Secrets Manager secret encrypted with the module's KMS key; External Secrets
    may read that one ARN.
  - Azure: an RBAC-mode Key Vault with purge protection and no public network access,
    reachable through a private endpoint; External Secrets gets "Key Vault Secrets
    User" on that vault.
  - Google Cloud: a Secret Manager secret; External Secrets gets `secretAccessor` on
    that secret, not on the project.
- The value is a JSON object of environment variables (see the fleet's ADR 0005). An
  operator or a separate pipeline writes it with the cloud CLI:
  `aws secretsmanager put-secret-value`, `az keyvault secret set`,
  `gcloud secrets versions add`.

## Consequences

- State never contains the gateway's API keys.
- A new cluster is not usable until someone sets the value. The External Secrets
  status shows exactly which secret is missing.
- Key Vault has no public endpoint, so writing the value requires network access to
  the VNet (a jump host, VPN or a pipeline runner inside it).
