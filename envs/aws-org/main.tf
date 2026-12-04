// AWS Organization rooted at the production account (330422590279), and the
// member account that holds the proof-of-geography pilot.
//
// WHY
//
// The proof-of-geography pilot runs one Nitro host per AWS region, including
// 15 opt-in regions production has no use for. While it ran in the
// production account, GuardDuty and IAM Access Analyzer covered only the
// regions production uses, so the production detection baseline had gaps it
// could not close without paying for detection in regions it does not use.
// The pilot moves to its own account; production keeps only its own regions.
//
// WHAT
//
//   - aws_organizations_organization: all features, so the management account
//     can enable opt-in regions in a member account (trusted access for
//     account.amazonaws.com). No SCPs yet.
//   - aws_organizations_account.pog_pilot: the pilot's account. Its root email
//     stays out of this public repository (terraform.tfvars, git-ignored; see
//     pog-pilot.example.tfvars). Administrators reach it from the management
//     account through OrganizationAccountAccessRole, which AWS creates with
//     the account.
//   - aws_account_region.pog_pilot: the opt-in regions the pilot uses, enabled
//     in the member account only.
//
// Both the organization and the account are prevent_destroy: deleting the
// organization requires removing every member first, and closing an account
// is a 90-day process that cannot be undone from here (close_on_deletion is
// false, so a destroy would only remove it from the organization).
//
// The member account's own baseline (GuardDuty, Access Analyzer, CloudTrail,
// the pilot's Terraform state bucket) lives in envs/aws-pog-pilot.
//
// WHO APPLIES IT
//
// The administrator that envs/tfstate-guard allows, from their own IAM user,
// never CI: state sits in quill-tf-state-prod, which refuses everyone else.
//
//   cd envs/aws-org
//   cp pog-pilot.example.tfvars terraform.tfvars   # then edit
//   terraform init
//   terraform plan -out=org.tfplan
//   terraform apply -parallelism=6 org.tfplan
//
// -parallelism=6: AWS allows at most six region opt-in operations in progress
// per account, and the provider does not serialize them. With Terraform's
// default of 10, the excess requests fail and leave a partial apply (a rerun
// with -parallelism=6 finishes it).
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "quill-tf-state-prod"
    key          = "envs/aws-org/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = ["330422590279"]
}

variable "pog_pilot_account_email" {
  description = "Root email of the proof-of-geography pilot account. Must not be used by any other AWS account."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.pog_pilot_account_email)) && !endswith(var.pog_pilot_account_email, "@example.com")
    error_message = "Set pog_pilot_account_email in terraform.tfvars (see pog-pilot.example.tfvars) to a real address no other AWS account uses."
  }
}

variable "pog_pilot_opt_in_regions" {
  description = "Opt-in regions the pilot runs in. Enabled in the pilot account only, never in production."
  type        = set(string)
  default = [
    "af-south-1",
    "ap-east-1",
    "ap-east-2",
    "ap-south-2",
    "ap-southeast-3",
    "ap-southeast-4",
    "ap-southeast-5",
    "ap-southeast-6",
    "ap-southeast-7",
    "ca-west-1",
    "eu-central-2",
    "eu-south-1",
    "eu-south-2",
    "il-central-1",
    "mx-central-1",
  ]
}

resource "aws_organizations_organization" "this" {
  feature_set                   = "ALL"
  aws_service_access_principals = ["account.amazonaws.com"]

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_account" "pog_pilot" {
  name              = "pog-pilot"
  email             = var.pog_pilot_account_email
  role_name         = "OrganizationAccountAccessRole"
  close_on_deletion = false

  tags = {
    Project = "proof-of-geography-pilot"
  }

  // role_name is only read at creation and AWS does not return it.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [role_name]
  }

  depends_on = [aws_organizations_organization.this]
}

resource "aws_account_region" "pog_pilot" {
  for_each = var.pog_pilot_opt_in_regions

  account_id  = aws_organizations_account.pog_pilot.id
  region_name = each.value
  enabled     = true

  timeouts {
    create = "60m"
    update = "60m"
  }
}

output "pog_pilot_account_id" {
  value = aws_organizations_account.pog_pilot.id
}

output "pog_pilot_admin_role_arn" {
  description = "Assume from the management account to administer the pilot account."
  value       = "arn:aws:iam::${aws_organizations_account.pog_pilot.id}:role/OrganizationAccountAccessRole"
}

// Opt-in regions the production account does not use. They were enabled
// 2026-11-28 and 2026-12-01 only for the proof-of-geography pilot, which now
// runs in the pog-pilot account. Disabled here so GuardDuty and Access
// Analyzer cover every region production has enabled. Apply only after the
// pilot's production-account hosts are destroyed: a disabled region's
// remaining resources become unreachable but are not deleted.
//
// eu-central-2, eu-south-1, eu-south-2 and il-central-1 are not listed yet:
// pilot hosts there stay until the Paris LLM demo, whose attested image bakes
// in the anchor list, is rebuilt against the pog-pilot fleet. Add them here
// once those hosts are destroyed.
variable "production_disabled_opt_in_regions" {
  description = "Opt-in regions kept disabled in the production account."
  type        = set(string)
  default = [
    "af-south-1",
    "ap-east-1",
    "ap-east-2",
    "ap-south-2",
    "ap-southeast-3",
    "ap-southeast-4",
    "ap-southeast-5",
    "ap-southeast-6",
    "ap-southeast-7",
    "ca-west-1",
    "me-central-1",
    "me-south-1",
    "mx-central-1",
  ]
}

resource "aws_account_region" "production_disabled" {
  for_each = var.production_disabled_opt_in_regions

  region_name = each.value
  enabled     = false

  timeouts {
    create = "60m"
    update = "60m"
  }
}
