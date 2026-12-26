data "aws_caller_identity" "current" {}

module "iam" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/iam?ref=<version>"
  count  = var.main_region ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"

  account_alias = { enabled = true, name = var.account_alias }
}

module "s3" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"
  count  = var.main_region || var.data_lake ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"

  encryption          = "aws_key"
  block_public_access = var.main_region ? {} : null
  s3_tables_catalog   = { create = var.data_lake }
}

module "ec2" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ec2?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
  encryption  = "aws_key"
}

module "ssm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "api_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/api-gateway?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/backup?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "catalog_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  count  = var.data_lake ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "data-catalog"
}

module "data_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/data-catalog?ref=<version>"
  count  = var.data_lake ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  kms_key_arn = module.catalog_key[0].arn
}
