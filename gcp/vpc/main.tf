terraform {
  required_version = ">= 1.0"
  
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

# VPC Network
resource "google_compute_network" "main" {
  project                 = var.project_id
  name                    = var.network_name
  description             = var.description
  auto_create_subnetworks = var.auto_create_subnetworks
  routing_mode            = var.routing_mode
}

# Subnets
resource "google_compute_subnetwork" "subnets" {
  for_each = { for subnet in var.subnets : subnet.subnet_name => subnet }

  project       = var.project_id
  name          = each.value.subnet_name
  ip_cidr_range = each.value.subnet_ip
  region        = each.value.subnet_region
  network       = google_compute_network.main.id
  description   = each.value.description

  private_ip_google_access = each.value.subnet_private_access

  log_config {
    aggregation_interval = var.enable_flow_logs ? var.flow_logs_interval : null
    flow_sampling        = var.enable_flow_logs ? var.flow_logs_sampling : null
    metadata             = var.enable_flow_logs ? "INCLUDE_ALL_METADATA" : null
  }

  dynamic "secondary_ip_range" {
    for_each = lookup(var.secondary_ranges, each.value.subnet_name, [])
    
    content {
      range_name    = secondary_ip_range.value.range_name
      ip_cidr_range = secondary_ip_range.value.ip_cidr_range
    }
  }
}

# Firewall Rules
resource "google_compute_firewall" "rules" {
  for_each = { for rule in var.firewall_rules : rule.name => rule }

  project     = var.project_id
  name        = each.value.name
  network     = google_compute_network.main.name
  description = each.value.description
  direction   = each.value.direction
  priority    = each.value.priority

  source_ranges = each.value.direction == "INGRESS" ? each.value.ranges : null
  source_tags   = each.value.source_tags

  target_tags = each.value.target_tags

  dynamic "allow" {
    for_each = each.value.allow
    
    content {
      protocol = allow.value.protocol
      ports    = allow.value.ports
    }
  }

  dynamic "deny" {
    for_each = each.value.deny
    
    content {
      protocol = deny.value.protocol
      ports    = deny.value.ports
    }
  }
}

# Cloud Router (for Cloud NAT)
resource "google_compute_router" "router" {
  for_each = { for subnet in var.subnets : subnet.subnet_region => subnet... }

  project = var.project_id
  name    = "${var.network_name}-router-${each.key}"
  region  = each.key
  network = google_compute_network.main.id
}

# Cloud NAT (for private instances to access internet)
resource "google_compute_router_nat" "nat" {
  for_each = google_compute_router.router

  project = var.project_id
  name    = "${var.network_name}-nat-${each.key}"
  router  = each.value.name
  region  = each.value.region

  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}
