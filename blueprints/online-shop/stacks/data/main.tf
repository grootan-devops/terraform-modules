data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"

  # With the environment in it, because one account may have several environments.
  backup_tag        = { Backup = "${local.base_name}-daily" }
  bucket_backup_tag = { Backup = "${local.base_name}-buckets" }

  supplier_api = "https://suppliers.${var.domain_name}"

  # stock tells every change to the pipe that watches for few pieces, and products to the search.
  tables = {
    products     = { stream = true }
    stock        = { stream = true }
    best-sellers = { stream = false }
  }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "data"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/rds/cluster/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/rds/proxy/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/kinesisfirehose/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/event-bus/${local.base_name}-*",
        ]
      }]
    }

    event-bus = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = ["arn:${local.partition}:events:${local.region}:${local.account_id}:event-busv2/${local.base_name}-*"] },
      ]
    }

    order-rights = {
      principals = { Service = ["verifiedpermissions.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:${local.partition}:verifiedpermissions::${local.account_id}:policy-store/*"] },
      ]
    }

    tables = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{
        test     = "StringLike"
        variable = "kms:EncryptionContext:aws:s3:arn"
        values   = ["arn:${local.partition}:s3tables:${local.region}:${local.account_id}:bucket/${local.base_name}-*"]
      }]
    }
  }
}

module "database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  tags        = local.backup_tag
  kms_key_arn = module.key.arn

  engine             = "aurora-postgresql"
  engine_version     = var.database_engine_version
  database_name      = "shop"
  subnet_ids         = var.subnet_ids["database"]
  security_group_ids = [var.security_group_ids["database"]]
  master_user        = { name = "dbadmin", secret_arn = var.database_password_secret_arn }
  iam_users          = ["shop"]
  data_api           = true

  instances  = { for number in range(var.database.copies) : "db${number + 1}" => {} }
  serverless = { min_capacity = var.database.min_capacity, max_capacity = var.database.max_capacity }
  insights   = var.database.insights
  proxy = !var.database.proxy ? null : {
    security_group_ids = [var.security_group_ids["database_proxy"]]
    logs               = { retention_days = var.log_retention_in_days }
    alarms             = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  }

  backup_retention_days = var.backup_days
  deletion_protection   = var.protect
  final_snapshot        = var.protect

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "shop"
  engine_version     = "9"
  kms_key_arn        = module.key.arn
  subnet_ids         = var.subnet_ids["app"]
  security_group_ids = [var.security_group_ids["cache"]]
  users              = { shop = { access_string = "on ~* +@all" } }
  usage_limits       = { storage_gb = { max = var.cache.max_storage_gb }, ecpu_per_second = { max = var.cache.max_ecpu } }
  alarms             = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts             = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "table" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"
  for_each = local.tables

  application         = var.application
  environment         = var.environment
  name                = each.key
  tags                = local.backup_tag
  partition_key       = { name = "id" }
  stream              = each.value.stream ? {} : null
  kms_key_arn         = module.key.arn
  deletion_protection = var.protect
  capacity            = { max_read_units = var.table_limits.read, max_write_units = var.table_limits.write }
  alarms              = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "invoices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "invoices"
  tags          = merge(local.bucket_backup_tag, { PersonalData = "yes" })
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect
  retention     = { delete_old_versions_after_days = var.old_file_versions_days }

  # Without these events the backup of the bucket misses all new files.
  notifications = { eventbridge = true }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "files"
  tags          = { PersonalData = "yes" }
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect

  # landing/ has raw records, suppliers/ price lists, code/ the scripts of the jobs and quarantine/ rows with errors.
  lifecycle_rules = {
    landing    = { prefix = "landing/", delete_after_days = var.landing_days }
    quarantine = { prefix = "quarantine/", delete_after_days = var.landing_days }
  }
  retention = { delete_old_versions_after_days = var.old_file_versions_days }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "lake"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect
  namespaces    = { bronze = {}, silver = {}, gold = {} }

  tables = {
    for key, table in var.tables : key => {
      namespace           = table.namespace
      schema              = table.schema
      snapshot_management = { max_snapshot_age_hours = var.go_back_hours }
    }
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "labels" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "labels"
  tags               = local.backup_tag
  kms_key_arn        = module.key.arn
  subnets            = var.app_subnet_ids_by_zone
  security_group_ids = [var.security_group_ids["files"]]
  access_points      = { labels = { path = "/labels" } }
  automatic_backup   = false
  alarms             = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "clicks" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "clicks"
  kms_key_arn = module.key.arn
  alarms      = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "to_lake" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"
  for_each = { clicks = { kinesis = { stream_arn = module.clicks.arn, kms_key_arn = module.key.arn } }, events = {} }

  application   = var.application
  environment   = var.environment
  name          = "${each.key}-to-lake"
  kms_key_arn   = module.key.arn
  stream_source = each.value
  bucket        = { arn = module.files.arn, error_path = "landing-errors/${each.key}/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/" }
  destination   = { s3 = { path = "landing/${each.key}/day=!{timestamp:yyyy-MM-dd}/" } }
  processing    = { add_newline = true }
  error_logs    = { create = true, retention_in_days = var.log_retention_in_days }
  alarms        = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "invoice_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application                = var.application
  environment                = var.environment
  name                       = "invoices"
  kms_key_arn                = module.key.arn
  visibility_timeout_seconds = 6 * var.function_timeout
  alarms                     = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "undelivered" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = var.application
  environment               = var.environment
  name                      = "undelivered-events"
  kms_key_arn               = module.key.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }
  alarms                    = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn, thresholds = { oldest_message_age = 60 } }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"

  application       = var.application
  environment       = var.environment
  name              = "shop"
  description       = "What happens in the shop: OrderPlaced, OrderPaid, StockLow and more, in detail.type."
  kms_key_arn       = module.key.arn
  retention_in_days = var.backup_days

  # The bus sends into encrypted queues, so its role needs their key.
  target_kms_key_arns = { queues = module.key.arn }

  subscribers = {
    invoices = {
      target_arn        = module.invoice_queue.arn
      description       = "Each paid order gets an invoice by mail."
      filters           = { data = jsonencode({ detail = { type = ["OrderPaid"] } }) }
      dead_letter_queue = { arn = module.undelivered.arn }
    }
    lake = {
      target_arn        = module.to_lake["events"].arn
      description       = "Every event, for the reports of the next morning."
      dead_letter_queue = { arn = module.undelivered.arn }
    }
  }

  subscriber_logs = { create = true, retention_in_days = var.log_retention_in_days }
  alarms          = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "mail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/ses/sending?ref=<version>"

  application        = var.application
  environment        = var.environment
  name               = "shop"
  identity           = var.domain_name
  mail_from          = { domain = "bounce.${var.domain_name}" }
  dmarc              = { policy = "quarantine" }
  reputation_metrics = var.alarms
  alarms             = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }

  templates = {
    invoice = {
      subject = "Your invoice {{order}}"
      html    = "<p>Thank you for your order {{order}}.</p><p><a href=\"{{link}}\">Your invoice</a></p>"
      text    = "Thank you for your order {{order}}. Your invoice: {{link}}"
    }
  }
}

module "mail_records" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "mail"
  type          = "public"
  domain_name   = var.hosted_zone.name
  existing_zone = { id = var.hosted_zone.id }

  records = {
    for key, record in module.mail.dns_records : key => {
      description = "Mail of the shop: ${key}"
      name        = record.name
      type        = record.type
      ttl         = record.ttl
      values      = record.records
    }
  }
}

module "customers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "customers"
  kms_key_arn         = module.key.arn
  deletion_protection = var.protect
  self_sign_up        = var.self_sign_up
  domain              = { prefix = "${local.base_name}-${local.account_id}" }
  groups              = { support = { description = "Sees the orders of all customers." } }

  # Until the domain is verified, Cognito sends the mail itself: only a few each day.
  email = !var.mail_ready ? null : {
    ses_identity_arn  = module.mail.arn
    from              = "Shop <login@${var.domain_name}>"
    configuration_set = module.mail.configuration_set_name
  }

  # Suppliers are programs: each has its own login, and its token is good for nothing but price lists.
  apis = { suppliers = { identifier = local.supplier_api, scopes = { write = "Send price lists" } } }
  clients = merge(
    {
      shop = {
        callback_urls = ["https://${var.domain_name}/callback"]
        logout_urls   = ["https://${var.domain_name}/"]
      }
    },
    { for name in var.suppliers : "supplier-${name}" => { type = "machine", secret = true, scopes = ["${local.supplier_api}/write"] } },
  )

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "order_rights" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "orders"
  description         = "Who may see which order."
  kms_key_arn         = module.key.arn
  deletion_protection = var.protect

  schema_json = jsonencode({
    Shop = {
      entityTypes = {
        User  = { memberOfTypes = ["Group"] }
        Group = {}
        Order = { shape = { type = "Record", attributes = { owner = { type = "Entity", name = "User" } } } }
      }
      actions = {
        for action in ["ViewOrder", "ReturnOrder"] : action => { appliesTo = { principalTypes = ["User"], resourceTypes = ["Order"] } }
      }
    }
  })

  policies = {
    own-orders = {
      description = "Customers see and return their own orders."
      statement   = "permit(principal is Shop::User, action in [Shop::Action::\"ViewOrder\", Shop::Action::\"ReturnOrder\"], resource is Shop::Order) when { resource.owner == principal };"
    }
    support = {
      description = "Support sees every order."
      statement   = "permit(principal in Shop::Group::\"support\", action == Shop::Action::\"ViewOrder\", resource is Shop::Order);"
    }
  }

  identity_source = {
    user_type = "Shop::User"
    cognito   = { user_pool_arn = module.customers.arn, client_ids = [module.customers.client_ids["shop"]], group_type = "Shop::Group" }
  }
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  kms_key_arn = module.key.arn
  timezone    = var.timezone
  include_s3  = true
  lock        = var.protect ? { min_days = 1 } : null

  plans = {
    # The databases have their own point-in-time recovery. This is one more backup each day.
    daily = {
      schedules = { daily = { keep_days = var.backup_days, continuous = false } }
      resources = { tags = local.backup_tag }
    }

    # Back to any second of these days.
    buckets = {
      schedules = { daily = { keep_days = var.backup_days, continuous = true } }
      resources = { tags = local.bucket_backup_tag }
    }
  }

  # Once a month AWS restores a table from its backup and deletes it again. That proves that the backups work.
  restore_tests = var.test_restores ? { tables = { resource_type = "DynamoDB", every = "month" } } : {}

  force_delete = !var.protect
  alarms       = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}
