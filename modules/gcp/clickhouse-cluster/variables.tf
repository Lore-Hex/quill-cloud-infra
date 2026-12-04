variable "project_id" {
  description = "GCP project holding the production analytics cluster."
  type        = string
}

variable "region" {
  description = "GCP region containing the existing default subnetwork. All nodes remain in this region while spreading across zones for quorum."
  type        = string
}

variable "network_name" {
  description = "Existing VPC to look up, not create. Production uses default because moving the live private cluster to an invented VPC would be a migration, not adoption."
  type        = string
}

variable "subnetwork_name" {
  description = "Existing regional subnetwork to look up, not create."
  type        = string
}

variable "nodes" {
  description = "ClickHouse members keyed by permanent node name. A map makes removal stable: deleting one member never renumbers the others. Each disk is one third of the analytics store."
  type = map(object({
    zone         = string
    machine_type = string
    disk_size_gb = number
    // Instance metadata, verbatim from the live node. Holds NAMES (which
    // Secret Manager entry to read), never values. Optional because the live
    // nodes genuinely differ -- see the env for the asymmetry.
    metadata = optional(map(string), {})
  }))
}

variable "service_account_id" {
  description = "Account id, without the project domain, for the identity attached to every ClickHouse node."
  type        = string
}

variable "network_tag" {
  description = "Tag shared by every node and targeted by both narrowly-scoped ingress rules."
  type        = string
}

variable "internal_firewall_name" {
  type = string
}

variable "internal_source_ranges" {
  description = "The private ranges of the cluster's clients (the subnets their workloads egress from). Never Internet, and never the whole VPC: the deny rule below refuses everything else internal."
  type        = list(string)
}

variable "internal_ports" {
  description = "Client ports: ClickHouse HTTP and native. Keeper and replication are node-to-node only (node_to_node_firewall_name)."
  type        = list(string)
}

variable "node_to_node_firewall_name" {
  description = "Allow rule between cluster members only (source and target are the cluster tag): Keeper client/raft, interserver replication, native and HTTP."
  type        = string
}

variable "internal_deny_firewall_name" {
  description = "Deny rule for every other internal source, ranked below the allows and above the network's default-allow-internal."
  type        = string
}

variable "internal_deny_source_ranges" {
  description = "Internal space to refuse unless an allow above matches. The default VPC's auto-mode subnets are all inside 10.128.0.0/9."
  type        = list(string)
}

variable "internal_deny_priority" {
  description = "Must be numerically greater than the allows (1000) and less than default-allow-internal (65534)."
  type        = number
  default     = 2000

  validation {
    condition     = var.internal_deny_priority > 1000 && var.internal_deny_priority < 65534
    error_message = "internal_deny_priority must sit between the allow rules (1000) and default-allow-internal (65534)."
  }
}

variable "health_check_firewall_name" {
  type = string
}

variable "health_check_source_ranges" {
  description = "Google's health-check ranges. They receive HTTP health access only, never ClickHouse native or Keeper access."
  type        = list(string)
}

variable "health_check_ports" {
  description = "Ports visible to Google's health checkers. Production exposes only ClickHouse HTTP on 8123."
  type        = list(string)
}

variable "internal_description" {
  description = "The live rule's description, verbatim. Omitting it plans a change that nulls it."
  type        = string
}

variable "health_check_description" {
  type = string
}

variable "service_account_display_name" {
  type = string
}
