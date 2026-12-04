// Security baseline of the proof-of-geography pilot account (member of the
// organization in envs/aws-org).
//
// WHAT
//
//   - GuardDuty and an account-level IAM Access Analyzer in every region the
//     pilot runs in (regions.tf).
//   - A multi-region CloudTrail trail with log file validation, into a
//     versioned, private bucket in this account (365-day retention).
//   - The S3 bucket that holds the pilot fleet's own Terraform state (the
//     proof-of-geography repository's infra/terraform/pilot-aws root).
//
// Nothing production uses runs in this account, and this account has no
// access to production: administrators reach it only from the management
// account through OrganizationAccountAccessRole.
//
// WHO APPLIES IT
//
// The administrator that envs/tfstate-guard allows, from their own IAM user in
// the management account, never CI (state sits in quill-tf-state-prod). The
// providers assume OrganizationAccountAccessRole in the pilot account.
//
//   cd envs/aws-pog-pilot
//   terraform init
//   terraform plan -out=pilot.tfplan
//   terraform apply pilot.tfplan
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
    key          = "envs/aws-pog-pilot/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

variable "account_id" {
  description = "The pilot account (output pog_pilot_account_id of envs/aws-org)."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id)) && var.account_id != "330422590279"
    error_message = "account_id must be the 12-digit pilot account, never the production account."
  }
}

locals {
  admin_role_arn = "arn:aws:iam::${var.account_id}:role/OrganizationAccountAccessRole"
  tags = {
    Project   = "proof-of-geography-pilot"
    ManagedBy = "quill-cloud-infra/envs/aws-pog-pilot"
  }
}

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

# ---------------------------------------------------------------------------
# CloudTrail
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "trail" {
  bucket = "pog-pilot-cloudtrail-${var.account_id}"
}

resource "aws_s3_bucket_public_access_block" "trail" {
  bucket                  = aws_s3_bucket.trail.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "trail" {
  bucket = aws_s3_bucket.trail.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "trail" {
  bucket = aws_s3_bucket.trail.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "trail" {
  bucket = aws_s3_bucket.trail.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "trail" {
  bucket = aws_s3_bucket.trail.id
  rule {
    id     = "expire-after-365-days"
    status = "Enabled"
    filter {}
    expiration {
      days = 365
    }
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

data "aws_iam_policy_document" "trail_bucket" {
  statement {
    sid       = "AWSCloudTrailAclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.trail.arn]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudtrail:us-east-1:${var.account_id}:trail/pog-pilot"]
    }
  }
  statement {
    sid       = "AWSCloudTrailWrite"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.trail.arn}/AWSLogs/${var.account_id}/*"]
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudtrail:us-east-1:${var.account_id}:trail/pog-pilot"]
    }
  }
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.trail.arn, "${aws_s3_bucket.trail.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "trail" {
  bucket = aws_s3_bucket.trail.id
  policy = data.aws_iam_policy_document.trail_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.trail]
}

resource "aws_cloudtrail" "pilot" {
  name                          = "pog-pilot"
  s3_bucket_name                = aws_s3_bucket.trail.id
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  depends_on = [aws_s3_bucket_policy.trail]
}

# ---------------------------------------------------------------------------
# Terraform state for the pilot fleet (proof-of-geography repository)
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "fleet_state" {
  bucket = "pog-pilot-tf-state-${var.account_id}"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "fleet_state" {
  bucket                  = aws_s3_bucket.fleet_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "fleet_state" {
  bucket = aws_s3_bucket.fleet_state.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "fleet_state" {
  bucket = aws_s3_bucket.fleet_state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "fleet_state" {
  bucket = aws_s3_bucket.fleet_state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "fleet_state" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.fleet_state.arn, "${aws_s3_bucket.fleet_state.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "fleet_state" {
  bucket = aws_s3_bucket.fleet_state.id
  policy = data.aws_iam_policy_document.fleet_state.json

  depends_on = [aws_s3_bucket_public_access_block.fleet_state]
}

output "fleet_state_bucket" {
  value = aws_s3_bucket.fleet_state.id
}

output "trail_arn" {
  value = aws_cloudtrail.pilot.arn
}
