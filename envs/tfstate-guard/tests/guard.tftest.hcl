# Render the real AWS policy document locally. No AWS credentials or backend.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
}

mock_provider "aws" {
  alias = "eu"
}

run "operator_scope" {
  command = plan
  override_data {
    target = data.aws_caller_identity.current
    values = { user_id = "AIDAUZ3VYTNDW2757WIYY" }
  }

  assert {
    condition = alltrue([
      for doc in values(data.aws_iam_policy_document.state) :
      alltrue([for s in jsondecode(doc.json).Statement : s.Effect == "Deny" && s.Principal == "*"]) &&
      alltrue([for s in jsondecode(doc.json).Statement : toset(flatten([s.Condition.StringEquals["aws:userid"]])) == toset(local.operator_ids) if !contains(["DenyInsecureTransport", "StateOnlyForAdministrators"], s.Sid)]) &&
      toset(one([for s in jsondecode(doc.json).Statement : s.Condition.StringNotEquals["aws:userid"] if s.Sid == "StateOnlyForAdministrators"])) == toset(concat([local.account_id], local.custodian_ids, local.operator_ids)) &&
      one([for s in jsondecode(doc.json).Statement : s.Condition.Bool["aws:SecureTransport"] if s.Sid == "DenyInsecureTransport"]) == "false" &&
      one([for s in jsondecode(doc.json).Statement : s.Condition.BoolIfExists["aws:MultiFactorAuthPresent"] if s.Sid == "RequireMFAForStateOperators"]) == "false" &&
      toset(one([for s in jsondecode(doc.json).Statement : s.NotAction if s.Sid == "OperatorsOnlyUseBackend"])) == toset(concat(local.config_reads, ["s3:ListBucket", "s3:GetObject", "s3:PutObject", "s3:DeleteObject"]))
    ])
    error_message = "Keep TLS, MFA, the explicit identity boundary, and the backend-only action ceiling."
  }

  assert {
    condition = alltrue(flatten([
      for k, bucket in local.state_buckets : [
        for action, keys in {
          GetObject    = concat(bucket.writable, bucket.read_only, bucket.native_locks)
          PutObject    = concat(bucket.writable, bucket.native_locks)
          DeleteObject = bucket.native_locks
        } :
        toset(flatten([one([for s in jsondecode(data.aws_iam_policy_document.state[k].json).Statement : s.NotResource if s.Sid == "RestrictOperator${action}"])])) == toset([for key in keys : "arn:aws:s3:::${bucket.name}/${key}"])
      ]
    ]))
    error_message = "Operator object access must be confined to the reviewed backend keys in each bucket."
  }
  assert {
    condition = alltrue(flatten([
      for b in values(local.state_buckets) : [
        for key in concat(b.writable, b.native_locks) :
        !startswith(key, "envs/tfstate-guard/") && !strcontains(key, "*") && !strcontains(key, "?")
      ]
    ])) && alltrue(flatten([for b in values(local.state_buckets) : [for key in b.native_locks : endswith(key, ".tflock")]]))
    error_message = "No wildcard keys, guard-state mutations, or state deletions for operators."
  }
}

run "backend_operator_cannot_apply_guard" {
  command = plan
  override_data {
    target = data.aws_caller_identity.current
    values = { user_id = "AIDAUZ3VYTNDSCWGEIYVV" }
  }
  expect_failures = [aws_s3_bucket_policy.prod, aws_s3_bucket_policy.eu]
}
