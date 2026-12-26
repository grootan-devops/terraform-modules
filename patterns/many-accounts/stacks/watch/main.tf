data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  # The trail is in the company account, and its name is fixed there: stacks/central.
  trail_arn = "arn:${local.partition}:cloudtrail:${local.region}:${var.company_account_id}:trail/${var.application}-${var.environment}-company"

  # Every account of the company may bring copies of its backups, and nothing else.
  copies = {
    copies = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:CreateGrant"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [var.organization.id] },
        { test = "StringLike", variable = "kms:ViaService", values = ["backup.*.amazonaws.com"] },
      ]
    }
  }
  lake_roles = {
    lake = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalAccount", values = [local.account_id] },
        {
          test     = "ArnLike"
          variable = "aws:PrincipalArn"
          values = [
            "arn:${local.partition}:iam::${local.account_id}:role/AmazonSecurityLake*",
            "arn:${local.partition}:iam::${local.account_id}:role/service-role/AmazonSecurityLake*",
            "arn:${local.partition}:iam::${local.account_id}:role/aws-service-role/lakeformation.amazonaws.com/AWSServiceRoleForLakeFormationDataAccess",
          ]
        },
      ]
    }
  }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "archive"
  deletion_window_in_days = 30
  key_policy_statements   = merge(local.copies, local.lake_roles)

  service_principals = {
    trail = {
      service     = "cloudtrail.amazonaws.com"
      actions     = ["kms:GenerateDataKey", "kms:Decrypt", "kms:DescribeKey"]
      source_arns = [local.trail_arn]
    }
  }
}

module "key_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.second }

  application             = var.application
  environment             = var.environment
  name                    = "archive"
  deletion_window_in_days = 30
  key_policy_statements   = merge(local.copies, local.lake_roles)
}

# Who did what in every account. Nobody in the other accounts can change or delete these files.
module "trail_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "trail"
  kms_key_arn = module.key.arn
  retention   = { delete_after_days = var.history_days }

  policy_statements = {
    TrailLooks = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["cloudtrail.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceArn", values = [local.trail_arn] }]
    }
    TrailWrites = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/AWSLogs/${var.company_account_id}/*", "/AWSLogs/${var.organization.id}/*"]
      principals        = [{ type = "Service", identifiers = ["cloudtrail.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceArn", values = [local.trail_arn] },
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
      ]
    }
  }
}

# One place to look at metrics, logs and traces of all accounts. A sink works for its own Region only.
module "look" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "company"
  sink        = { allowed_sources = [var.organization.id], share = ["metrics", "logs", "traces"] }
}

module "look_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.second }

  application = var.application
  environment = var.environment
  name        = "company"
  sink        = { allowed_sources = [var.organization.id], share = ["metrics", "logs", "traces"] }
}

module "vault" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "copies"
  kms_key_arn        = module.key.arn
  accept_copies_from = { company = { organization_id = var.organization.id } }
  lock               = { min_days = 7 }
}

module "vault_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"
  providers = { aws = aws.second }

  application        = var.application
  environment        = var.environment
  name               = "copies"
  kms_key_arn        = module.key_second.arn
  accept_copies_from = { company = { organization_id = var.organization.id } }
  lock               = { min_days = 7 }
}

module "security_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-lake?ref=<version>"
  count  = var.lake_ready ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = "lake"
  kms_key_arn   = module.key.arn
  retention     = { delete_after_days = var.history_days }
  other_regions = { (var.second_region) = { kms_key_arn = module.key_second.arn, copy_to_main_region = true, retention = { delete_after_days = 30 } } }

  # Of all accounts and both Regions. Each one costs by size.
  sources = { for name in var.lake_sources : name => {} }
}
