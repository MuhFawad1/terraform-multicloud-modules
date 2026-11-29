# ADR 0005: What the tests prove, and what they do not

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

Applying three clusters on three clouds in every pull request would cost money, take
tens of minutes, and need cloud credentials in CI that can create and destroy
clusters. Pull requests from branches must not hold that much power (ADR 0002).
Without a real apply, the checks have to be explicit about what they cover.

## Decision

Four layers, all in CI, none needing cloud credentials:

| Layer | Proves | Does not prove |
|---|---|---|
| `terraform validate` against the real AWS 6, azurerm 5 and Google 8 schemas | every argument exists and has the right type | that the cloud accepts the values |
| `terraform test` with `mock_provider` (31 runs) | the security properties of what each module asks for: private endpoints, encryption keys, exact trust subjects, least-privilege scopes, names the fleet depends on, and that unsafe inputs are rejected | anything computed by the cloud |
| tflint with the AWS, azurerm and Google rulesets | invalid instance types, deprecated arguments, provider-specific mistakes | runtime behaviour |
| Trivy misconfiguration scan, failing on any finding | known insecure patterns, with each exception justified inline | business-specific policy |

The assertions test intent rather than restating the code. For example, "External
Secrets may read the gateway secret only" compares the policy's resource with the
secret's ARN; it does not compare it with a literal string.

## Consequences

- A pull request gets feedback in about a minute: the jobs run in parallel, and the
  slowest is validation.
- Quotas, regional SKU availability, subscription feature flags (AKS host encryption
  needs `EncryptionAtHost` registered) and API enablement are only found on a real
  apply. A scheduled apply-and-destroy in a sandbox account per cloud is on the
  roadmap.
- Trivy found one real issue during development, the project-wide GKE admin grant
  (ADR 0002).
