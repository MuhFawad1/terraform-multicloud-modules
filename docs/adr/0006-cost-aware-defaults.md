# ADR 0006: Cost-aware defaults that stay safe for production

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

Defaults decide most bills: nobody revisits them once a cluster works. Several
managed-Kubernetes charges are invisible until the invoice arrives.

## Decision

| Default | Why |
|---|---|
| EKS `upgrade_policy = STANDARD` | A cluster left on an old version would otherwise move to extended support, six times the hourly control-plane price. The upgrade becomes a forcing function instead of a silent cost. |
| One NAT gateway per zone; `nat_gateway_per_az = false` for dev | Zone-outage tolerance in production; a single NAT gateway (hourly charge and data processing) in dev |
| AKS `Standard` tier (uptime SLA) only when `environment = "prod"` | The SLA is worth paying for only where someone is paged |
| AKS ephemeral OS disks, Azure CNI Overlay | No managed-disk charge for OS disks; pods take no VNet addresses, so the VNet does not need to be sized for pods |
| GKE cost allocation on | Per-namespace cost in the billing export, the basis for showback per team |
| GKE managed Prometheus off | The fleet already runs kube-prometheus-stack; paying for both duplicates ingestion |
| Log retention 90 days, as a variable | Audit-log retention is a compliance decision, not an accident of defaults |

## Consequences

- Production defaults are the safe ones. Cheaper options are explicit variables that
  show up in review.
- EKS version upgrades cannot be postponed indefinitely. When standard support ends,
  AWS upgrades the cluster itself.
