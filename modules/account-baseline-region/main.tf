// Per-region detection baseline for an account: a GuardDuty detector and an
// account-level IAM Access Analyzer. Instantiate once per enabled region with
// that region's provider.
terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

data "aws_region" "current" {}

resource "aws_guardduty_detector" "this" {
  enable                       = true
  finding_publishing_frequency = "SIX_HOURS"
  tags                         = var.tags
}

resource "aws_accessanalyzer_analyzer" "this" {
  analyzer_name = "account-${data.aws_region.current.region}"
  type          = "ACCOUNT"
  tags          = var.tags
}

output "guardduty_detector_id" {
  value = aws_guardduty_detector.this.id
}
