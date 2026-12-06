variable "project_id" {
  type = string
}

variable "region" {
  type        = string
  description = "Region of the instance. Immutable: changing it replaces the instance, which prevent_destroy refuses."
}

variable "network_name" {
  type        = string
  description = "Existing VPC the control plane egresses into. It is looked up, never created here. The private address and the peering range live in it."
}

variable "instance_name" {
  type        = string
  description = "Cloud SQL instance name. Choose it once: changing it replaces the instance, which prevent_destroy refuses."
}

variable "database_name" {
  type        = string
  description = "The one database the exchange uses. The application applies its own schema inside it."
}

variable "tier" {
  type        = string
  description = "Machine shape. db-custom-1-3840 is 1 vCPU and 3.75 GB: one round a minute per grade is a small load, and the shape can be raised in place with a restart."
}

variable "availability_type" {
  type        = string
  description = "ZONAL (one machine) or REGIONAL (a synchronous standby in a second zone, about twice the cost: compute and storage both)."

  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.availability_type)
    error_message = "availability_type must be ZONAL or REGIONAL."
  }
}

variable "disk_size_gb" {
  type        = number
  description = "Starting disk. It grows by itself up to disk_autoresize_limit_gb and never shrinks; after creation this value is ignored."
}

variable "disk_autoresize_limit_gb" {
  type        = number
  description = "Limit for ordinary automatic disk growth. Cloud SQL may go past it for critical maintenance, so it is not a hard spending cap. It is not an alert either: a disk that runs out can stop the instance, so storage needs an alert of its own. To grow past it on purpose, raise this value: a finite limit must be at least the current disk size, and 0 removes the limit."
}

variable "backup_start_time" {
  type        = string
  description = "Start of the daily backup window, HH:MM in UTC."
}

variable "retained_backups" {
  type        = number
  description = "How many daily backups are kept. At least 7, matching the configured transaction-log retention; use at least 8 so the seven-day recovery window is not cut short at the oldest backup."

  validation {
    condition     = var.retained_backups >= 7
    error_message = "retained_backups must be at least 7, the number of days of transaction log this module is configured to keep."
  }
}

variable "maintenance_day" {
  type        = number
  description = "Day of the maintenance window, 1 (Monday) to 7 (Sunday)."
}

variable "maintenance_hour_utc" {
  type        = number
  description = "Hour of the maintenance window, 0 to 23, UTC."
}

variable "private_range_name" {
  type        = string
  description = "Name of the address range reserved in the VPC for Google-managed services."
}

variable "private_range_address" {
  type        = string
  description = "First address of that range. Named explicitly so it cannot land on a block the network will want later; it must not overlap any subnet of the VPC."
}

variable "private_range_prefix_length" {
  type        = number
  description = "Size of that range. A /20 holds sixteen /24 blocks, the unit Cloud SQL allocates in; how far that goes depends on which services and regions come later. A reservation costs nothing."
}

variable "labels" {
  type        = map(string)
  description = "Labels on the instance, for cost reports and for finding it."
}

variable "client_service_accounts" {
  type        = list(string)
  description = "Emails of the service accounts that may log in. Each gets a database login and the instance-user role for this instance only. Nothing here grants rights inside the database: the login that owns the tables gets its schema through the bootstrap described in main.tf, and any further login has to be granted what it needs inside the database separately."
}
