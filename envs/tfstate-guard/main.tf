// Bucket policies for the two Terraform state buckets, quill-tf-state-prod
// (us-east-1, envs/prod) and quill-tf-state-eu (eu-west-3, envs/aws-eu-prod).
//
// WHY
//
// State files carry secrets. Before this root, the buckets blocked public
// access but had no bucket policy, so any identity in the account whose IAM
// policy allows S3 could read state: on 2026-11-20 the policy simulator found
// the GitHub Actions deploy role (PowerUserAccess) could, beside the human
// administrator. Nothing in CI needs state: this repository's CI runs
// `terraform init -backend=false`, and the CI-applied quill-router infra keeps
// its state in GCS.
//
// WHAT
//
// TLS is mandatory. State access is an explicit, version-controlled list,
// not the identity that most recently ran Terraform. Others (including CI)
// retain only the existing bucket configuration reads. These are Denies,
// not grants: the caller still needs the corresponding IAM permissions.
// Backend operators need an MFA session. They may list the bucket, read
// the configured default-workspace state files, update ordinary state, and
// create/delete native lockfiles. They cannot delete state, read historical
// versions, change bucket controls, or write/lock this guard's own state.
// envs/prod uses its existing DynamoDB lock; this root does not change IAM.
//
// WHO APPLIES IT
//
// A listed custodian applies this root. Backend operators apply ordinary AWS
// roots, not this guard. Add or retire identities by reviewed change; verify
// the immutable IAM UserId with iam get-user. A recreated user or assumed role
// does not inherit the exception. Never add CI, whole groups or wildcard IDs.
//
// ONE IDENTITY THROUGHOUT. The backend and the providers must authenticate as
// the same IAM user, which Terraform cannot check: the backend can carry its
// own credentials. Run init, plan and apply in one shell with one AWS_PROFILE,
// pass no -backend-config, and review the saved plan before applying it.
//
// If the policy ever locks out the administrator, the account root user can
// read, replace or delete a bucket policy even when it denies root, unless an
// Organizations or VPC endpoint policy blocks those calls.
//
//   cd envs/tfstate-guard
//   aws sts get-caller-identity          # the administrator's IAM user
//   terraform init -reconfigure
//   terraform plan -out=guard.tfplan     # only the two bucket policies
//   terraform apply guard.tfplan
//
// This root's own state sits in quill-tf-state-prod under its own key, so the
// policy guards it too.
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
    key          = "envs/tfstate-guard/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

locals {
  account_id = "330422590279"

  state_buckets = {
    prod = {
      name     = "quill-tf-state-prod", region = "us-east-1"
      writable = ["envs/prod/terraform.tfstate", "envs/aws-access/terraform.tfstate", "envs/aws-org/terraform.tfstate", "envs/aws-pog-pilot/terraform.tfstate"]
      # prod uses DynamoDB, and the guard lock is custodian-only.
      native_locks = ["envs/aws-access/terraform.tfstate.tflock", "envs/aws-org/terraform.tfstate.tflock", "envs/aws-pog-pilot/terraform.tfstate.tflock"]
      read_only    = ["envs/tfstate-guard/terraform.tfstate"]
    }
    eu = {
      name         = "quill-tf-state-eu", region = "eu-west-3"
      writable     = ["envs/aws-eu-prod/terraform.tfstate"]
      native_locks = ["envs/aws-eu-prod/terraform.tfstate.tflock"]
      read_only    = []
    }
  }

  # aws:userid for an IAM user (including GetSessionToken) is its unique ID.
  # The root user has the 12-digit account ID; role sessions use ROLEID:session.
  custodian_ids = ["AIDAUZ3VYTNDW2757WIYY"]
  operator_ids  = ["AIDAUZ3VYTNDSCWGEIYVV"]
  state_ids     = concat([local.account_id], local.custodian_ids, local.operator_ids)

  // Bucket configuration reads that stay open to the account's other
  // identities. Everything else is denied to them.
  config_reads = [
    "s3:GetBucket*",
    "s3:GetAccelerateConfiguration",
    "s3:GetAnalyticsConfiguration",
    "s3:GetEncryptionConfiguration",
    "s3:GetIntelligentTieringConfiguration",
    "s3:GetInventoryConfiguration",
    "s3:GetLifecycleConfiguration",
    "s3:GetMetricsConfiguration",
    "s3:GetReplicationConfiguration",
    "s3:ListTagsForResource",
  ]

  applying_custodian = contains(local.custodian_ids, data.aws_caller_identity.current.user_id)
}

provider "aws" {
  region              = local.state_buckets.prod.region
  allowed_account_ids = [local.account_id]
}

provider "aws" {
  alias               = "eu"
  region              = local.state_buckets.eu.region
  allowed_account_ids = [local.account_id]
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "state" {
  for_each = local.state_buckets

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = ["arn:aws:s3:::${each.value.name}", "arn:aws:s3:::${each.value.name}/*"]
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

  statement {
    sid         = "StateOnlyForAdministrators"
    effect      = "Deny"
    not_actions = local.config_reads
    resources   = ["arn:aws:s3:::${each.value.name}", "arn:aws:s3:::${each.value.name}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringNotEquals"
      variable = "aws:userid"
      values   = local.state_ids
    }
  }

  statement {
    sid         = "RequireMFAForStateOperators"
    effect      = "Deny"
    not_actions = local.config_reads
    resources   = ["arn:aws:s3:::${each.value.name}", "arn:aws:s3:::${each.value.name}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:userid"
      values   = local.operator_ids
    }
    condition {
      test     = "BoolIfExists"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["false"]
    }
  }

  statement {
    sid         = "OperatorsOnlyUseBackend"
    effect      = "Deny"
    not_actions = concat(local.config_reads, ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"])
    resources   = ["arn:aws:s3:::${each.value.name}", "arn:aws:s3:::${each.value.name}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:userid"
      values   = local.operator_ids
    }
  }

  dynamic "statement" {
    for_each = {
      GetObject    = concat(each.value.writable, each.value.read_only, each.value.native_locks)
      PutObject    = concat(each.value.writable, each.value.native_locks)
      DeleteObject = each.value.native_locks
    }
    content {
      sid           = "RestrictOperator${statement.key}"
      effect        = "Deny"
      actions       = ["s3:${statement.key}"]
      not_resources = [for key in statement.value : "arn:aws:s3:::${each.value.name}/${key}"]
      principals {
        type        = "*"
        identifiers = ["*"]
      }
      condition {
        test     = "StringEquals"
        variable = "aws:userid"
        values   = local.operator_ids
      }
    }
  }
}

resource "aws_s3_bucket_policy" "prod" {
  bucket = local.state_buckets.prod.name
  policy = data.aws_iam_policy_document.state["prod"].json

  lifecycle {
    precondition {
      condition     = local.applying_custodian
      error_message = "Apply this guard only as a listed IAM user custodian in the designated account."
    }
  }
}

resource "aws_s3_bucket_policy" "eu" {
  provider = aws.eu
  bucket   = local.state_buckets.eu.name
  policy   = data.aws_iam_policy_document.state["eu"].json

  lifecycle {
    precondition {
      condition     = local.applying_custodian
      error_message = "Apply this guard only as a listed IAM user custodian in the designated account."
    }
  }
}
