data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  backup_tag = { Backup = "${local.base_name}-daily" }

  # A copy of the key has the same ID, so only the Region in its ARN differs.
  copies = var.copy_region == null ? {} : { (var.copy_region) = { kms_key_arn = replace(module.key.arn, local.region, var.copy_region) } }

  through_access_point = var.copy_region == null ? {} : {
    MultiRegionAccessPoint = {
      actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListBucket"]
      principals = [{ type = "AWS", identifiers = ["arn:aws:iam::${local.account_id}:root"] }]
      conditions = [{ test = "StringEquals", variable = "s3:DataAccessPointArn", values = [module.pictures_everywhere[0].arn] }]
    }
  }
}

# Same account, two Regions: one key with a copy in the second Region.
module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "data"
  deletion_window_in_days = var.protect ? 30 : 7
  multi_region            = var.copy_region != null
  replicas                = var.copy_region == null ? {} : { second = { region = var.copy_region } }
}

module "database_password" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "database"
  description             = "Password of the main user of the database, as {\"username\": \"dbadmin\", \"password\": \"...\"}."
  kms_key_arn             = module.key.arn
  recovery_window_in_days = var.protect ? 30 : 7
  alerts                  = { changes = { sns_topic_arn = var.alarm_topic_arn } }
}

module "app_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app"
  description             = "Keys and logins that the shop reads in both Regions, as JSON."
  kms_key_arn             = module.key.arn
  replicas                = local.copies
  recovery_window_in_days = var.protect ? 30 : 7
}

# Both Regions read and write their own copy, and AWS keeps them the same.
module "carts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "carts"
  tags                = local.backup_tag
  partition_key       = { name = "customer_id" }
  ttl                 = { attribute_name = "delete_after" }
  kms_key_arn         = module.key.arn
  deletion_protection = var.protect
  replicas            = { for region, copy in local.copies : region => { kms_key_arn = copy.kms_key_arn, deletion_protection = var.protect } }
  alarms              = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "pictures" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application       = var.application
  environment       = var.environment
  name              = "pictures"
  tags              = local.backup_tag
  kms_key_arn       = module.key.arn
  force_destroy     = !var.protect
  policy_statements = local.through_access_point

  # Without these events the backup of the bucket misses all new files.
  notifications = { eventbridge = true }

  replication = {
    for region, copy in local.copies : "second" => {
      bucket_arn     = module.pictures_second[0].ready.arn
      kms_key_arn    = copy.kms_key_arn
      delete_markers = true
      two_way        = true
    }
  }
}

module "pictures_second" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  providers = { aws = aws.second }
  count     = var.copy_region == null ? 0 : 1

  application       = var.application
  environment       = var.environment
  name              = "pictures"
  kms_key_arn       = local.copies[var.copy_region].kms_key_arn
  force_destroy     = !var.protect
  policy_statements = local.through_access_point

  replication = {
    home = {
      bucket_arn     = module.pictures.ready.arn
      kms_key_arn    = module.key.arn
      delete_markers = true
      two_way        = true
    }
  }
}

# One address for the files of both Regions. AWS takes the nearest bucket.
module "pictures_everywhere" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/multi-region-access-point?ref=<version>"
  count  = var.copy_region == null ? 0 : 1

  application = var.application
  environment = var.environment
  name        = "pictures"
  buckets = {
    (local.region)    = { name = module.pictures.name, kms_key_arn = module.key.arn }
    (var.copy_region) = { name = module.pictures_second[0].name, kms_key_arn = local.copies[var.copy_region].kms_key_arn }
  }
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "daily"
  kms_key_arn = module.key.arn
  include_s3  = true

  # Another account, in both Regions: who breaks into this account cannot delete these copies.
  # Here the pictures can go back to any second. A copy goes back only to its own time.
  plans = {
    daily = {
      schedules = { daily = { keep_days = var.backup_days, continuous = true, copy_to = { for name, arn in var.copy_vault_arns : name => { vault_arn = arn } } } }
      resources = { tags = local.backup_tag }
    }
  }

  force_delete = !var.protect
  alarms       = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
