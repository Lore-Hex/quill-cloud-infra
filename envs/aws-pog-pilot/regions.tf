// Per-region providers and detection baseline for the pilot account, one per
// region the pilot runs in (17 default + 15 opt-in). Opt-in regions are
// enabled by envs/aws-org first. Generated list; keep it in step with
// var.pog_pilot_opt_in_regions in envs/aws-org.

provider "aws" {
  alias                  = "af_south_1"
  region                 = "af-south-1"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_east_1"
  region                 = "ap-east-1"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_east_2"
  region                 = "ap-east-2"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ap_northeast_1"
  region              = "ap-northeast-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ap_northeast_2"
  region              = "ap-northeast-2"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ap_northeast_3"
  region              = "ap-northeast-3"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ap_south_1"
  region              = "ap-south-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_south_2"
  region                 = "ap-south-2"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ap_southeast_1"
  region              = "ap-southeast-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ap_southeast_2"
  region              = "ap-southeast-2"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_southeast_3"
  region                 = "ap-southeast-3"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_southeast_4"
  region                 = "ap-southeast-4"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_southeast_5"
  region                 = "ap-southeast-5"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_southeast_6"
  region                 = "ap-southeast-6"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ap_southeast_7"
  region                 = "ap-southeast-7"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "ca_central_1"
  region              = "ca-central-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "ca_west_1"
  region                 = "ca-west-1"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "eu_central_1"
  region              = "eu-central-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "eu_central_2"
  region                 = "eu-central-2"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "eu_north_1"
  region              = "eu-north-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "eu_south_1"
  region                 = "eu-south-1"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "eu_south_2"
  region                 = "eu-south-2"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "eu_west_1"
  region              = "eu-west-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "eu_west_2"
  region              = "eu-west-2"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "eu_west_3"
  region              = "eu-west-3"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "il_central_1"
  region                 = "il-central-1"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias                  = "mx_central_1"
  region                 = "mx-central-1"
  allowed_account_ids    = [var.account_id]
  skip_region_validation = true
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "sa_east_1"
  region              = "sa-east-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "us_east_1"
  region              = "us-east-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "us_east_2"
  region              = "us-east-2"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "us_west_1"
  region              = "us-west-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

provider "aws" {
  alias               = "us_west_2"
  region              = "us-west-2"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn = local.admin_role_arn
  }
  default_tags {
    tags = local.tags
  }
}

module "baseline_af_south_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.af_south_1 }
}

module "baseline_ap_east_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_east_1 }
}

module "baseline_ap_east_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_east_2 }
}

module "baseline_ap_northeast_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_northeast_1 }
}

module "baseline_ap_northeast_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_northeast_2 }
}

module "baseline_ap_northeast_3" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_northeast_3 }
}

module "baseline_ap_south_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_south_1 }
}

module "baseline_ap_south_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_south_2 }
}

module "baseline_ap_southeast_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_1 }
}

module "baseline_ap_southeast_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_2 }
}

module "baseline_ap_southeast_3" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_3 }
}

module "baseline_ap_southeast_4" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_4 }
}

module "baseline_ap_southeast_5" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_5 }
}

module "baseline_ap_southeast_6" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_6 }
}

module "baseline_ap_southeast_7" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ap_southeast_7 }
}

module "baseline_ca_central_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ca_central_1 }
}

module "baseline_ca_west_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.ca_west_1 }
}

module "baseline_eu_central_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_central_1 }
}

module "baseline_eu_central_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_central_2 }
}

module "baseline_eu_north_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_north_1 }
}

module "baseline_eu_south_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_south_1 }
}

module "baseline_eu_south_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_south_2 }
}

module "baseline_eu_west_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_west_1 }
}

module "baseline_eu_west_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_west_2 }
}

module "baseline_eu_west_3" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.eu_west_3 }
}

module "baseline_il_central_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.il_central_1 }
}

module "baseline_mx_central_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.mx_central_1 }
}

module "baseline_sa_east_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.sa_east_1 }
}

module "baseline_us_east_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.us_east_1 }
}

module "baseline_us_east_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.us_east_2 }
}

module "baseline_us_west_1" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.us_west_1 }
}

module "baseline_us_west_2" {
  source    = "../../modules/account-baseline-region"
  providers = { aws = aws.us_west_2 }
}
