// Human administrators of the TrustedRouter GCP projects.
//
// WHY THIS ROOT ONLY IMPORTS
//
// Google refuses to grant roles/owner through setIamPolicy to a user outside
// the projects' organization: the grant has to be an invitation sent from the
// Cloud console, and it takes effect only when the person accepts it. Every
// administrator here has a work email outside that organization, so Terraform
// cannot create these bindings, only adopt them. The steps per person are:
//
//   1. An existing owner opens IAM in the console for each project in
//      local.projects, grants the person Owner, and the person accepts the
//      invitation email.
//   2. Add the person's email to terraform.tfvars and apply here. The plan
//      must show only imports and no changes. Until the person accepts every
//      invitation, planning fails with "Cannot find binding for ...", which is
//      the signal to wait, not to work around.
//
// Removing a person from var.administrators plans the removal of their Owner
// bindings, which works through the API.
//
// The projects are the TrustedRouter production and disaster-recovery
// projects. The organization holds other businesses' projects too; this root
// does not grant anything at the organization level.
//
// The list of people stays out of this public repository: it lives in
// terraform.tfvars (git-ignored; see administrators.example.tfvars) and in
// state. The validation below refuses an empty list, so a missing tfvars file
// cannot plan the removal of every administrator.
//
// WHO APPLIES IT
//
// An existing project owner, never CI, with that owner's own application
// default credentials: a GOOGLE_APPLICATION_CREDENTIALS that points at a
// service account cannot read every project's IAM policy. State sits beside
// envs/gcp-prod's.
//
//   cd envs/gcp-access
//   unset GOOGLE_APPLICATION_CREDENTIALS
//   cp administrators.example.tfvars terraform.tfvars   # then edit
//   terraform init
//   terraform plan -out=access.tfplan   # imports only, 0 to add
//   terraform apply access.tfplan
terraform {
  required_version = ">= 1.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {
    bucket = "quill-cloud-proxy-tfstate"
    prefix = "envs/gcp-access"
  }
}

provider "google" {}

variable "administrators" {
  description = "Work emails of the people who own the TrustedRouter projects. Each must have accepted a console Owner invitation for every project first."
  type        = set(string)

  validation {
    condition     = length(var.administrators) > 0
    error_message = "No administrators: copy administrators.example.tfvars to terraform.tfvars. An empty list would remove every Owner binding this root manages."
  }

  validation {
    condition     = alltrue([for email in var.administrators : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email))])
    error_message = "Each administrator must be an email address."
  }
}

locals {
  projects = ["quill-cloud-proxy", "trustedrouter-dr"]

  owner_bindings = {
    for pair in setproduct(local.projects, var.administrators) :
    "${pair[0]} ${pair[1]}" => { project = pair[0], email = pair[1] }
  }
}

import {
  for_each = local.owner_bindings

  to = google_project_iam_member.owner[each.key]
  id = "${each.value.project} roles/owner user:${each.value.email}"
}

resource "google_project_iam_member" "owner" {
  for_each = local.owner_bindings

  project = each.value.project
  role    = "roles/owner"
  member  = "user:${each.value.email}"
}
