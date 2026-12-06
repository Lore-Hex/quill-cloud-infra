// The token exchange's own PostgreSQL.
//
// Pool, the token auction (quill-router: src/trusted_router/token_auction and
// docs/design/token-auction.md), keeps its order book in a database of its
// own and not in the system of record. Three reasons, from that document:
// the book is a queue with heavy churn, which Spanner is not built for;
// nothing the exchange does may share fate with the request path; and the
// exchange reaches the credit ledger only through an outbox table, so the
// most this database can ask the ledger for is bounded by its own rows.
//
// The root that calls this module (envs/gcp-prod) otherwise adopts
// infrastructure that already exists. This instance does NOT exist yet: the
// first apply CREATES it. A plan that proposes to create resources is
// correct for this module, and only for this module.
//
// WHAT IS HERE: the instance, its private address, one database, and the
// login of each service account allowed to use it.
//
// WHAT IS NOT HERE: the schema. `schema.sql` in quill-router is applied by
// the application (`AuctionBook.apply_schema`), exactly as Spanner's DDL
// belongs to the application's migration tooling.
//
// ALSO NOT HERE, and owed before this instance holds real orders: its
// alerts. Storage headroom, instance down, failed backups, and connection,
// CPU and memory pressure belong with the alerts the other stores already
// have, which quill-router's reliability scripts create; how old the oldest
// unapplied ledger instruction is and whether rounds are running are the
// application's to report.
//
// BOOTSTRAP (one time, after the first apply). A service account's login
// starts with only what PostgreSQL gives every role, which does not include
// creating a schema, and this provider version has no argument to grant
// more (`database_roles` on google_sql_user arrived in provider 7.18). So a
// person lends the login that will own the tables the instance's admin role
// for as long as the application needs to create a schema of its own:
//
//   gcloud sql users assign-roles LOGIN --project=PROJECT \
//     --instance=INSTANCE --type=CLOUD_IAM_SERVICE_ACCOUNT \
//     --database-roles=cloudsqlsuperuser
//
// then has the application run its schema step, and takes the role back:
//
//   gcloud sql users assign-roles LOGIN --project=PROJECT \
//     --instance=INSTANCE --type=CLOUD_IAM_SERVICE_ACCOUNT \
//     --revoke-existing-roles
//
// LOGIN is a value of this module's `client_logins` output. Both commands
// are calls to the Cloud SQL API, so they need no route into the VPC. The
// schema step does: it is the application itself, connecting from inside
// the VPC as LOGIN and without switching roles, so that what it creates
// belongs to LOGIN and not to the admin role. A database created through
// the API belongs to `cloudsqlsuperuser`, which is why membership is enough
// to create a schema in it. The second command revokes every database role
// the login was given this way; it has no other. Afterwards the login owns
// its schema and tables and, beyond what PostgreSQL gives everyone, nothing
// else on the instance.
//
// THE TABLES MUST NOT LIVE IN `public`. The schema step has to create a
// schema of the application's own (`CREATE SCHEMA`, as LOGIN) and put every
// table in it. LOGIN then owns that schema and can add tables and indexes
// to it later with nothing lent again. In `public` it could not: since
// PostgreSQL 15 an ordinary role may by default use `public` but not create
// in it, so without a further grant on that schema LOGIN could not create a
// new table or index there once the admin role is taken back.
//
// The schema step must also be safe to run again after the role is taken
// back. So it must not issue `CREATE SCHEMA` when the schema is already
// there, not even with `IF NOT EXISTS`: PostgreSQL checks the right to
// create in the database before it looks whether the schema exists, and
// LOGIN no longer has that right. Look the schema up first and create it
// only when it is missing.
//
// That schema step is also the FIRST LOGIN through the condition on the
// instance-user binding at the bottom of this file. The condition has the
// form Google documents for Cloud SQL instances, but nothing has logged in
// through it yet. If the login is refused for lack of
// `cloudsql.instances.login` while the binding exists, suspect the
// condition first.
//
// None of this has been run, because the instance does not exist yet. What
// shows that it worked: the schema step succeeds; after the revoke the
// login no longer appears as a member of `cloudsqlsuperuser`, the schema
// and its tables are owned by the login, the schema step run once more
// still succeeds, and an ordinary round still runs.
//
// REACHABILITY: private address only. The control plane's Cloud Run services
// already use Direct VPC egress on the default network (that is how they
// reach ClickHouse), so they reach this instance over the same network. No
// public address means no database endpoint the Internet can route to and
// nothing to allow-list. It does not mean only the control plane can reach
// the port: anything inside the VPC can open a connection. What decides who
// gets in is the IAM login below and then PostgreSQL's own privileges.
// Private addresses for Google-managed services need a range reserved
// in the VPC and one peering to servicenetworking; this module creates both,
// because the network had no peering and no reserved range when this was
// written (checked 2026-12-05). If a peering to servicenetworking exists by
// the time this is applied, import it instead of creating a second one, and
// keep every range it already carries in `reserved_peering_ranges` (or use
// one of them for this instance): the list here names only this module's
// range, so a plan after a bare import would drop the others from the
// peering. The range is named explicitly, outside 10.128.0.0/9, because an
// auto-mode network hands every new region a subnet from that block.
//
// A private address is reachable from every region of the VPC, so the
// control plane's other regions can reach it too, at the cost of the
// distance. Rounds, the lapse sweep and the ledger worker belong in this
// instance's region.
//
// A LOCK MUST KEEP ITS SERVER SESSION. The ledger worker serializes each
// order with a session-level advisory lock held across a call to the credit
// ledger. A pooler in transaction mode (Managed Connection Pooling, or
// PgBouncer set that way) hands each transaction to whichever server session
// is free, which silently breaks a session lock. Do not put one in front of
// this instance. A connection the application checks out and holds, or a
// pooler in session mode, keeps the session and is fine.
//
// IF THE FIRST APPLY FAILS PART WAY. Do not simply apply again. Any create
// may have succeeded on Google's side even though Terraform reported a
// failure: an instance whose creation timed out, or a database whose
// operation finished after the provider stopped waiting, can exist without
// being in state. So first look at the failed operation, then compare what
// exists with `terraform state list`. Then:
//   - what exists, is healthy and is missing from state: import it;
//   - what state marks as tainted but is healthy on Google's side:
//     `terraform untaint` it. Replacing it is not a way out. A tainted
//     instance makes every plan fail, because `prevent_destroy` refuses the
//     replacement. A tainted peering, database or login would only be
//     forgotten, not deleted (`deletion_policy = "ABANDON"`): it still
//     exists, and creating a database or login that exists fails;
//   - what exists and is really broken, whether state marks it tainted or
//     does not know it: a person removes it by hand first, and only then
//     lets Terraform create it again. For the instance that means turning
//     off its API deletion protection on purpose and deleting it with
//     gcloud or the console. The two Terraform guards stay in the
//     configuration: once the deletion has completed, the next ordinary
//     plan refreshes state and proposes a plain create, and applying it
//     creates a new instance with all three locks;
//   - what is truly missing: let the retry create it.
// Importing, untainting and creating what is missing need no lock removed:
// keep all three on.

terraform {
  required_version = ">= 1.7"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

// The existing VPC is looked up, never created or changed here, for the same
// reason the ClickHouse module looks it up.
data "google_compute_network" "this" {
  name    = var.network_name
  project = var.project_id
}

resource "google_compute_global_address" "private_services" {
  project       = var.project_id
  name          = var.private_range_name
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = var.private_range_address
  prefix_length = var.private_range_prefix_length
  network       = data.google_compute_network.this.id
}

resource "google_service_networking_connection" "private_services" {
  network                 = data.google_compute_network.this.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services.name]

  // The peering belongs to the whole VPC, not to this instance: any other
  // Google-managed service on the network would come to share it. Removing
  // this block from the configuration must forget it, never delete it.
  deletion_policy = "ABANDON"
}

resource "google_sql_database_instance" "this" {
  project          = var.project_id
  name             = var.instance_name
  region           = var.region
  database_version = "POSTGRES_17"

  // Three locks on the same door. `prevent_destroy` below makes any plan
  // that would destroy the instance fail, for as long as this block stays
  // in the configuration; this one makes the provider refuse the delete;
  // the one inside `settings` makes the API refuse it, console and gcloud
  // included.
  deletion_protection = true

  settings {
    edition = "ENTERPRISE"
    tier    = var.tier

    // REGIONAL keeps a standby in a second zone with synchronous
    // replication: a zone failure costs a minute or two and no committed
    // write, at roughly twice the cost (compute and storage both). ZONAL is
    // one machine in one zone: a zone failure stops the exchange (and
    // nothing else: no live request reads this database) until the zone
    // returns, or until someone restores to a new instance, which gives up
    // the last few minutes of writes (see the backup block). Open orders are
    // money held for buyers, so ZONAL is for a pilot whose orders can be
    // written off. Changing it is an in-place update with a short restart.
    availability_type = var.availability_type

    disk_type             = "PD_SSD"
    disk_size             = var.disk_size_gb
    disk_autoresize       = true
    disk_autoresize_limit = var.disk_autoresize_limit_gb

    deletion_protection_enabled = true

    user_labels = var.labels

    ip_configuration {
      ipv4_enabled    = false
      private_network = data.google_compute_network.this.id
      // Refuse unencrypted connections even inside the VPC. This does not
      // make a client check who it is talking to: verifying the server's
      // certificate is the application's connection setting.
      ssl_mode = "ENCRYPTED_ONLY"
    }

    // Losing this database loses the open orders and any ledger instruction
    // not yet applied: a charge still waiting is never collected and a
    // release still waiting leaves its hold in place. Point-in-time recovery
    // restores to the latest archived log, typically within five minutes of
    // the failure; the nightly backup alone would leave that window a day
    // wide. A restore is a new instance and a client cutover, and the minutes
    // it gives up can include the record that an instruction was applied, so
    // after any restore orders and ledger instructions have to be reconciled
    // against the ledger before rounds resume. The instructions' idempotency
    // keys are what make re-applying them safe. `retained_backups` daily
    // backups are kept; transaction-log retention is configured for seven
    // days.
    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = var.backup_start_time
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = var.retained_backups
        retention_unit   = "COUNT"
      }
    }

    // Service accounts log in with their own identity; no password exists
    // for the application to hold or leak.
    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }

    // The exchange's rule is short transactions: one left open holds back
    // vacuum for every table. A session idle inside a transaction for a
    // minute is a bug or a dead client, so the server ends it. The ledger
    // worker's lock session is idle OUTSIDE a transaction and is unaffected.
    database_flags {
      name  = "idle_in_transaction_session_timeout"
      value = "60000"
    }

    // Log any lock wait longer than a second: the book takes its locks in
    // one order and its rounds never wait, so a logged wait is worth reading.
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }

    insights_config {
      query_insights_enabled  = true
      record_application_tags = false
      record_client_address   = false
    }

    maintenance_window {
      day          = var.maintenance_day
      hour         = var.maintenance_hour_utc
      update_track = "stable"
    }
  }

  // The instance cannot take a private address until the peering exists.
  depends_on = [google_service_networking_connection.private_services]

  lifecycle {
    prevent_destroy = true

    // The disk grows by itself. Once it has, the configured size is smaller
    // than the real one, and the provider treats a smaller disk as a
    // replacement, which prevent_destroy then refuses: every later plan
    // would fail. So the size is a starting value only. To enlarge the disk
    // on purpose, do it with gcloud or the console.
    ignore_changes = [settings[0].disk_size]
  }
}

resource "google_sql_database" "exchange" {
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = var.database_name

  // Removing this block from the configuration must never drop the database.
  deletion_policy = "ABANDON"
}

// One login per service account. Cloud SQL names a service account's
// database user by its email without the ".gserviceaccount.com" suffix.
resource "google_sql_user" "client" {
  for_each = toset(var.client_service_accounts)

  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = trimsuffix(each.value, ".gserviceaccount.com")
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"

  // The login owns nothing by itself, but a user that owns tables cannot be
  // dropped; leave that decision to a person. So taking an email out of
  // `client_service_accounts` removes its IAM binding below, which takes
  // back this module's permission to log in (it does not close sessions
  // already open, and a grant made elsewhere would still work), and leaves
  // the database role behind. Drop the role by hand; or, if the account is
  // added back, import it, because creating a login that already exists
  // fails.
  deletion_policy = "ABANDON"
}

// Logging in with IAM needs this role. It is granted on the project because
// Cloud SQL has no per-instance IAM policy, and narrowed to this one
// instance by condition, so it opens no other instance created later. The
// role also carries the permission to run SQL through the Cloud SQL API;
// that path additionally needs a setting on the instance which is off by
// default and which nothing here turns on.
resource "google_project_iam_member" "instance_user" {
  for_each = toset(var.client_service_accounts)

  project = var.project_id
  role    = "roles/cloudsql.instanceUser"
  member  = "serviceAccount:${each.value}"

  condition {
    title       = "exchange-postgres-only"
    description = "Log in to the token exchange's PostgreSQL instance and no other."
    expression  = "resource.type == \"sqladmin.googleapis.com/Instance\" && resource.name == \"projects/${var.project_id}/instances/${var.instance_name}\""
  }
}
