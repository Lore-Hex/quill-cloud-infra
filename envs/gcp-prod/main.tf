// The GCP production layout.
//
// This root module describes what EXISTS today, so `terraform plan` is a drift
// detector rather than a wish. Everything here except `module.exchange_postgres`
// was provisioned before this file and must be IMPORTED, not created -- see
// README. A plan that proposes to create any of it means the import did not
// happen, and applying it would build duplicate infrastructure beside live
// production. Each ClickHouse node's disk is one third of the analytics store;
// each enclave MIG serves a whole region.
//
// WHAT IS AND IS NOT HERE
//
//   IS:      the three-node operational-analytics ClickHouse cluster -- the
//            layout half: firewall rules, service account, machines and disks.
//            The existing default VPC and default us-central1 subnetwork are
//            looked up because adopting a cluster is not permission to redesign
//            its network.
//
//   IS:      the STATIC half of the enclave fleet: regional MIG shells, the
//            workload service account, and the public-TLS firewall. Stable
//            layout belongs in this same GCP production state.
//
//   IS NOT:  the MEASURED half of the enclave fleet: instance templates carry
//            the image digest and attested metadata. quill-cloud-proxy's
//            tools/deploy-gcp-mig.sh rotates them on every deploy behind
//            attestation gates plan/apply cannot express. The MIG resources
//            therefore ignore their version; Terraform owns the shells, not
//            the measured release.
//
//   IS:      the Spanner instance shell and its autoscaling policy -- adopted
//            2026-08-25 after launch day proved a hand-sized instance is the
//            whole fleet's single capacity knob (all three clouds authorize
//            and settle through it). Databases and DDL stay app-owned.
//
//   IS:      the token exchange's PostgreSQL -- the ONE module in this
//            root that did not exist before its block was written. Its
//            first apply CREATES the private address range, the peering
//            that carries it, the instance, its database, and one database
//            login plus one IAM binding per client service account: six
//            resources with the defaults. For `module.exchange_postgres`,
//            and only for it, a plan that proposes to create is the correct
//            plan; once applied, a converged plan shows no changes there
//            either. The schema stays app-owned.
//
//   IS NOT:  the control plane, its remaining databases' schema, KMS keys,
//            secrets or load balancers. Those predate this file and are next;
//            adding them means importing live state, which is a change worth
//            reviewing on its own rather than bundled with adoption of the
//            analytics cluster.

module "clickhouse" {
  source = "../../modules/gcp/clickhouse-cluster"

  project_id      = var.project_id
  region          = var.region
  network_name    = var.network_name
  subnetwork_name = var.subnetwork_name
  nodes           = var.clickhouse_nodes

  service_account_id = var.service_account_id
  network_tag        = var.network_tag

  internal_firewall_name = var.internal_firewall_name
  internal_source_ranges = var.internal_source_ranges
  internal_ports         = var.internal_ports

  node_to_node_firewall_name  = var.node_to_node_firewall_name
  internal_deny_firewall_name = var.internal_deny_firewall_name
  internal_deny_source_ranges = var.internal_deny_source_ranges

  health_check_firewall_name = var.health_check_firewall_name
  health_check_source_ranges = var.health_check_source_ranges
  health_check_ports         = var.health_check_ports

  // The live objects' human-written strings, verbatim. These exist on the real
  // resources; a config that omits them plans to null them, and the plan stops
  // being a drift detector the day it is permanently dirty.
  internal_description         = "ClickHouse HTTP+native from the client subnets only"
  health_check_description     = "GCP health checks for private ClickHouse ILB"
  service_account_display_name = "TrustedRouter ClickHouse replicas"
}

module "spanner" {
  source = "../../modules/gcp/spanner"

  project_id    = var.project_id
  instance_name = var.spanner_instance_name

  // The live object's strings, verbatim (same rule as the descriptions above).
  instance_config              = "nam6"
  display_name                 = "TrustedRouter (nam6)"
  edition                      = "ENTERPRISE_PLUS"
  default_backup_schedule_type = "AUTOMATIC"

  min_processing_units             = 1000
  max_processing_units             = 4000
  high_priority_cpu_target_percent = 55
  storage_target_percent           = 90
}

module "enclave_fleet" {
  source = "../../modules/gcp/enclave-fleet"

  project_id    = var.project_id
  network_name  = var.network_name
  regional_migs = var.enclave_regional_migs

  service_account_id           = var.enclave_service_account_id
  service_account_display_name = "Quill Cloud workload (Confidential Space)"

  public_tls_firewall_name = var.enclave_public_tls_firewall_name
  network_tag              = var.enclave_network_tag
}

// Pool, the token auction, keeps its order book here and not in Spanner
// (quill-router: docs/design/token-auction.md). NEW infrastructure: see the
// header of this file and of the module before reading a plan.
module "exchange_postgres" {
  source = "../../modules/gcp/exchange-postgres"

  project_id   = var.project_id
  region       = var.region
  network_name = var.network_name

  instance_name = var.exchange_postgres_instance_name
  database_name = "exchange"

  tier              = var.exchange_postgres_tier
  availability_type = var.exchange_postgres_availability_type

  disk_size_gb             = 10
  disk_autoresize_limit_gb = 100

  // Both in UTC. The daily backup may start anywhere in the four hours from
  // 08:00 to 12:00 (00:00 to 04:00 in Pacific standard time, 01:00 to 05:00
  // in daylight time). Sunday maintenance starts within the hour that begins
  // at 12:00 (04:00 standard, 05:00 daylight), once the backup's start window
  // has closed and still in what should be the quietest hours of the week. A
  // backup that started late can still be running then: nothing orders the two.
  backup_start_time    = "08:00"
  retained_backups     = 14
  maintenance_day      = 7
  maintenance_hour_utc = 12

  // The conventional name lets the console recognise the range. The block
  // sits below 10.128.0.0/9 (which an auto-mode network keeps for its own
  // subnets) and clear of the one custom subnet in 10.94.8.0/26.
  private_range_name          = "google-managed-services-default"
  private_range_address       = var.exchange_postgres_private_range_address
  private_range_prefix_length = 20

  client_service_accounts = var.exchange_postgres_client_service_accounts

  labels = {
    service     = "token-exchange"
    environment = "prod"
    managed-by  = "terraform"
  }
}
