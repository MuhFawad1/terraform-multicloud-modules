# ADR 0004: Private by default; public API access only for listed CIDRs

- **Status:** Accepted
- **Date:** 2026-11-29

## Context

A Kubernetes API reachable from the internet is one credential leak or one CVE away
from a cluster takeover. Most teams open it "temporarily" and never close it.

## Decision

- With no CIDRs given, the API is private on every cloud: EKS private endpoint only,
  AKS private cluster, GKE private endpoint. Nodes are always private. They have no
  public IPs and reach the internet only through NAT.
- Listing CIDRs opens the public endpoint to those ranges only. A validation rule
  rejects `0.0.0.0/0` on all three modules, and a test proves it.
- Node credentials cannot leak to pods: IMDSv2 with hop limit 1 on EKS, the GKE
  metadata server, and workload identity everywhere.
- Kubernetes secrets are encrypted with a customer-managed key on EKS and GKE. AKS uses
  platform-managed encryption of etcd, plus host encryption of node disks.

## Consequences

- CI and operators need a network path to private clusters: self-hosted runners in
  the VPC/VNet, a VPN, or an authorized CIDR for a dev cluster.
- The Argo CD hub needs the same reachability to the clusters it manages. Peering or
  private connectivity is a prerequisite that these modules leave to the network team.
