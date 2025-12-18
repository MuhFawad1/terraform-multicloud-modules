output "network_id" {
  description = "The ID of the VPC network"
  value       = google_compute_network.main.id
}

output "network_name" {
  description = "The name of the VPC network"
  value       = google_compute_network.main.name
}

output "network_self_link" {
  description = "The URI of the VPC network"
  value       = google_compute_network.main.self_link
}

output "subnet_ids" {
  description = "Map of subnet names to IDs"
  value       = { for k, v in google_compute_subnetwork.subnets : k => v.id }
}

output "subnet_self_links" {
  description = "Map of subnet names to self links"
  value       = { for k, v in google_compute_subnetwork.subnets : k => v.self_link }
}

output "subnet_regions" {
  description = "Map of subnet names to regions"
  value       = { for k, v in google_compute_subnetwork.subnets : k => v.region }
}

output "router_ids" {
  description = "Map of region to Cloud Router IDs"
  value       = { for k, v in google_compute_router.router : k => v.id }
}

output "nat_ids" {
  description = "Map of region to Cloud NAT IDs"
  value       = { for k, v in google_compute_router_nat.nat : k => v.id }
}
