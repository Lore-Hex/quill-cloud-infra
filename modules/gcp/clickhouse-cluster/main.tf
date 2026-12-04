// One cloud's operational-analytics store: a private, three-node ClickHouse
// cluster with Keeper replication.
//
// settle -> tr_operational_analytics_outbox (Postgres) -> drain -> HERE
//
// Each cloud owns its own analytics, with no cross-cloud replication. That is
// the same rule the rest of the separation architecture follows, and for a
// regional deployment it is also what lets a data-residency claim survive
// contact with an auditor: operational rows about that region's traffic never
// leave it.
//
// GCP is deliberately different from the single-node Azure and AWS layouts.
// Every node holds one third of the replicated analytics store, and Keeper on
// 9181/9234 is the coordination layer that makes these three machines a
// cluster rather than three unrelated ClickHouse servers.
//
// ---------------------------------------------------------------------------
// WHAT THIS MODULE DOES NOT DO, DELIBERATELY
// ---------------------------------------------------------------------------
//   * It does not install ClickHouse or Keeper. That happens in the startup
//     script because the package install, the schema, the cluster topology and
//     the password fetch are a boot-time sequence with retries -- not
//     declarative state Terraform can converge on. Terraform owns the LAYOUT:
//     the firewall, the identity, the disks and the machines.
//
//   * It does not invent a network for resources that already live on GCP's
//     default VPC and default us-central1 subnetwork. Those objects are looked
//     up, not created, so adopting this cluster cannot reroute the enclave
//     fleet or anything else already sharing that network.
//
//   * It does not manage the drain. The drain is code shipped onto the nodes
//     and a systemd unit, not infrastructure layout.
//
// ---------------------------------------------------------------------------
// WHY THE NODES ARE PRIVATE
// ---------------------------------------------------------------------------
// A ClickHouse with a public address is protected by a password alone. The
// control plane that reads it is already inside this VPC, so no network
// interface has an access_config and therefore none has an external IP. The
// only non-VPC ingress is 8123 from Google's documented health-check ranges.

terraform {
  required_version = ">= 1.7"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

data "google_compute_network" "clickhouse" {
  name    = var.network_name
  project = var.project_id
}

data "google_compute_subnetwork" "clickhouse" {
  name    = var.subnetwork_name
  project = var.project_id
  region  = var.region
}

resource "google_compute_firewall" "internal" {
  name    = var.internal_firewall_name
  project = var.project_id
  network = data.google_compute_network.clickhouse.self_link

  direction     = "INGRESS"
  source_ranges = var.internal_source_ranges
  target_tags   = [var.network_tag]
  description   = var.internal_description

  // Client access: 8123 (HTTP) and 9000 (native), from the clients' own
  // subnets only. Keeper and replication are node_to_node; every other
  // internal source is refused by internal_deny. Never Internet/0.0.0.0/0:
  // see the header.
  //
  // One allow block PER PORT, dynamically, because that is the shape the live
  // rule actually has. A single four-port block is functionally identical, but
  // Terraform diffs structure, not effect -- describing the same policy in a
  // different shape reads as permanent drift, and a drift detector that is
  // never clean is a drift detector nobody believes.
  dynamic "allow" {
    for_each = var.internal_ports
    content {
      protocol = "tcp"
      ports    = [allow.value]
    }
  }

  // Logged so the rollout (see internal_deny) can confirm client traffic
  // matches this rule, not default-allow-internal, before the deny exists.
  log_config {
    metadata = "EXCLUDE_ALL_METADATA"
  }
}

// Cluster members reach each other on every TCP port: Keeper client (9181)
// and raft (9234), interserver replication (9009, which until 2026-12 reached
// the nodes only through the network's default-allow-internal), native (9000)
// and HTTP (8123). Source and target are both the cluster tag, so nothing
// else matches.
resource "google_compute_firewall" "node_to_node" {
  name    = var.node_to_node_firewall_name
  project = var.project_id
  network = data.google_compute_network.clickhouse.self_link

  direction   = "INGRESS"
  priority    = 1000
  source_tags = [var.network_tag]
  target_tags = [var.network_tag]
  description = "ClickHouse cluster members to each other only (Keeper, replication, native, HTTP)"

  allow {
    protocol = "tcp"
  }

  // Logged so the rollout can prove this rule is effective before the deny
  // exists: member traffic also passes default-allow-internal, so "replication
  // still works" proves nothing. Look for ALLOWED entries whose
  // jsonPayload.rule_details.reference names this rule.
  log_config {
    metadata = "EXCLUDE_ALL_METADATA"
  }
}

// Every other internal source is refused. Ranked below the allows above and
// above default-allow-internal (priority 65534, every port from 10.128.0.0/9),
// so for the cluster's nodes it overrides that network-wide rule without
// touching any other host. Google's health checks (35.191.0.0/16,
// 130.211.0.0/22), IAP (35.235.240.0/20) and the feed subnet (10.94.8.0/26)
// are outside 10.128.0.0/9 and keep their own rules.
resource "google_compute_firewall" "internal_deny" {
  name    = var.internal_deny_firewall_name
  project = var.project_id
  network = data.google_compute_network.clickhouse.self_link

  direction     = "INGRESS"
  priority      = var.internal_deny_priority
  source_ranges = var.internal_deny_source_ranges
  target_tags   = [var.network_tag]
  description   = "Refuse other internal sources to ClickHouse; clients and members are allowed above"

  deny {
    protocol = "all"
  }

  // Logged, so anything legitimate this refuses shows up in Cloud Logging
  // (jsonPayload.rule_details.reference names this rule) instead of as a
  // silent analytics outage.
  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }

  // Created only after the allows exist. That orders the API calls, not
  // their effect: GCP can take seconds to minutes to make a source-tag rule
  // effective. Roll out in two targeted applies:
  //   1. -target internal -target node_to_node.
  //   2. Only once Cloud Logging shows fresh ALLOWED connections between
  //      members attributed to node_to_node (rule_details.reference), and
  //      client traffic attributed to internal, -target internal_deny.
  //   Then watch this rule's log for any refused legitimate source.
  depends_on = [
    google_compute_firewall.internal,
    google_compute_firewall.node_to_node,
  ]
}

resource "google_compute_firewall" "health_check" {
  name    = var.health_check_firewall_name
  project = var.project_id
  network = data.google_compute_network.clickhouse.self_link

  direction     = "INGRESS"
  source_ranges = var.health_check_source_ranges
  target_tags   = [var.network_tag]
  description   = var.health_check_description

  // Health checks need the HTTP endpoint and nothing else. In particular,
  // Google's probes never need the native protocol or either Keeper port.
  allow {
    protocol = "tcp"
    ports    = var.health_check_ports
  }
}

resource "google_service_account" "clickhouse" {
  account_id   = var.service_account_id
  project      = var.project_id
  display_name = var.service_account_display_name

  lifecycle {
    // A recreated service account may have the same email but it gets a new
    // immutable identity. IAM bindings keyed to the old identity no longer
    // authorize the nodes, so a tidy-looking replacement can leave all three
    // machines booted but unable to reach what their workload needs.
    prevent_destroy = true
  }
}

resource "google_compute_instance" "node" {
  // Names, not numeric positions, are the stable identity of cluster members.
  // Removing tr-clickhouse-2 must never rename or recreate tr-clickhouse-3.
  for_each = var.nodes

  name         = each.key
  project      = var.project_id
  zone         = each.value.zone
  machine_type = each.value.machine_type
  tags         = [var.network_tag]
  metadata     = each.value.metadata

  // API-level deletion protection, ON at the provider too. The live nodes have
  // it, the provider defaults it to false, and an imported resource inherits
  // the DEFAULT into its plan -- so leaving this unstated meant the first
  // `terraform apply` would have quietly STRIPPED the protection the operator
  // set. prevent_destroy below only guards Terraform's own destroys; this
  // guards everyone else's.
  deletion_protection = true

  boot_disk {
    // The disk must OUTLIVE the machine. auto_delete defaults to true, and
    // true arms a data-loss coupling: delete the instance for any reason --
    // console mistake, quota reaper, a future migration -- and a third of the
    // analytics store goes with it. The live disks were created with this off;
    // stating it keeps the plan honest and the coupling disarmed.
    auto_delete = false

    initialize_params {
      size = each.value.disk_size_gb
    }
  }

  network_interface {
    network    = data.google_compute_network.clickhouse.self_link
    subnetwork = data.google_compute_subnetwork.clickhouse.self_link
    // No access_config. Its absence is the security property.
  }

  service_account {
    email  = google_service_account.clickhouse.email
    scopes = ["cloud-platform"]
  }

  lifecycle {
    // EACH DISK IS A THIRD OF THE ANALYTICS STORE. Recreating one of these
    // machines to pick up a config change discards a cluster member's data,
    // and doing that casually can turn a degraded cluster into lost quorum.
    prevent_destroy = true

    // startup-script is boot provisioning: changing it is meaningless to an
    // already-booted node, but Terraform can read the metadata diff as a
    // machine replacement. attached_disk is ignored because operators perform
    // manual disk recovery and expansion; Terraform must not turn that work
    // into a detach or replacement of part of the analytics store.
    ignore_changes = [metadata["startup-script"], attached_disk]
  }
}
