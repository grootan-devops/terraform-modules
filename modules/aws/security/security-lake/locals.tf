locals {
  rendered_name     = "${var.application}-${var.environment}-${var.name}"
  main_region       = data.aws_region.current.region
  all_regions       = distinct(concat([local.main_region], sort(keys(var.other_regions))))
  aws_policy_prefix = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  customer_keys = var.encryption == "customer_key" ? merge(
    { for region, settings in var.other_regions : region => settings.kms_key_arn },
    { (local.main_region) = var.kms_key_arn },
  ) : {}

  kms_key_ids = { for region in local.all_regions : region => var.encryption == "customer_key" ? local.customer_keys[region] : "S3_MANAGED_KEY" }

  retentions = merge(
    { for region, settings in var.other_regions : region => settings.retention == null ? var.retention : settings.retention },
    { (local.main_region) = var.retention },
  )

  lifecycles = { for region, retention in local.retentions : region => retention.delete_after_days == 0 && length(retention.move_after_days) == 0 ? [] : [retention] }

  bucket_arns = merge(
    { for region, lake in aws_securitylake_data_lake.other : region => lake.s3_bucket_arn },
    { (local.main_region) = aws_securitylake_data_lake.this.s3_bucket_arn },
  )

  source_regions = { for name, source in var.sources : name => source.regions == null ? toset(local.all_regions) : source.regions }

  custom_sources = merge([
    for name, source in var.custom_sources : {
      for region in(source.regions == null ? [local.main_region] : tolist(source.regions)) :
      "${name}-${region}" => merge(source, { name = name, region = region })
    }
  ]...)

  subscriber_regions  = { for label, subscriber in var.subscribers : label => subscriber.region == null ? local.main_region : subscriber.region }
  notifications       = { for label, subscriber in var.subscribers : label => subscriber.notification if subscriber.notification != null }
  https_notifications = anytrue([for notification in values(local.notifications) : notification.https != null])
  copies              = anytrue([for settings in values(var.other_regions) : settings.copy_to_main_region])
  copied_regions      = sort([for region, settings in var.other_regions : region if settings.copy_to_main_region])

  role_arns = {
    metastore    = var.roles.metastore.role == null ? one(module.metastore_role[*].arn) : var.roles.metastore.role.arn
    replication  = var.roles.replication.role == null ? one(module.replication_role[*].arn) : var.roles.replication.role.arn
    notification = var.roles.notification.role == null ? one(module.notification_role[*].arn) : var.roles.notification.role.arn
  }

  crawler_role_arns = { for name in keys(var.custom_sources) : name => var.roles.crawler.role == null ? module.crawler_role[name].arn : var.roles.crawler.role.arn }

  bucket_pattern   = "arn:${data.aws_partition.current.partition}:s3:::aws-security-data-lake-*"
  bucket_name_arns = { for region in local.all_regions : region => "arn:${data.aws_partition.current.partition}:s3:::aws-security-data-lake-${region}-*" }
  own_account      = [{ test = "StringEquals", variable = "s3:ResourceAccount", values = [data.aws_caller_identity.current.account_id] }]

  metastore_statements = {
    UseKeys = {
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = values(local.customer_keys)
      conditions = [{ test = "StringLike", variable = "kms:ViaService", values = [for service in ["s3", "sqs"] : "${service}.*.${data.aws_partition.current.dns_suffix}"] }]
    }
  }

  replication_statements = merge(
    {
      ReadSource = {
        actions = [
          "s3:GetObjectLegalHold", "s3:GetObjectRetention", "s3:GetObjectVersion", "s3:GetObjectVersionAcl",
          "s3:GetObjectVersionForReplication", "s3:GetObjectVersionTagging", "s3:GetReplicationConfiguration", "s3:ListBucket",
        ]
        resources  = flatten([for region in local.copied_regions : [local.bucket_name_arns[region], "${local.bucket_name_arns[region]}/*"]])
        conditions = local.own_account
      }

      WriteCopy = {
        actions    = ["s3:GetObjectVersionTagging", "s3:ReplicateDelete", "s3:ReplicateObject", "s3:ReplicateTags"]
        resources  = ["${local.bucket_name_arns[local.main_region]}/*"]
        conditions = local.own_account
      }
    },
    {
      for sid, key in {
        DecryptSource = { action = "kms:Decrypt", regions = local.copied_regions }
        EncryptCopy   = { action = "kms:Encrypt", regions = [local.main_region] }
        } : sid => {
        actions   = [key.action]
        resources = [for region in key.regions : local.customer_keys[region]]
        conditions = [
          { test = "StringLike", variable = "kms:ViaService", values = [for region in key.regions : "s3.${region}.${data.aws_partition.current.dns_suffix}"] },
          { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [for region in key.regions : local.bucket_name_arns[region]] },
        ]
      } if var.encryption == "customer_key"
    },
  )

  crawler_statements = {
    for name, source in var.custom_sources : name => merge(
      {
        ReadFiles = {
          actions    = ["s3:GetObject", "s3:PutObject"]
          resources  = [for item in values(local.custom_sources) : "${lookup(local.bucket_arns, item.region, local.bucket_pattern)}/ext/${name}/*" if item.name == name]
          conditions = []
        }
      },
      {
        for sid in ["UseKeys"] : sid => {
          actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
          resources  = [for item in values(local.custom_sources) : lookup(local.customer_keys, item.region, var.kms_key_arn) if item.name == name]
          conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [for item in values(local.custom_sources) : "${lookup(local.bucket_arns, item.region, local.bucket_pattern)}*" if item.name == name] }]
        } if var.encryption == "customer_key"
      },
    )
  }

  alarm_sources = { for name in keys(var.sources) : "${lower(name)}_size" => name if contains(local.source_regions[name], local.main_region) }

  alarms = {
    for key, name in local.alarm_sources : key => {
      description         = "Security Lake stores more than ${var.alarms.thresholds[key]} GiB of ${name} in ${local.main_region}. Look which account sends so much, and limit accounts or retention."
      comparison_operator = "GreaterThanThreshold"
      threshold           = var.alarms.thresholds[key] * 1073741824
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      treat_missing_data  = "notBreaching"

      metric_queries = {
        size = {
          expression  = "SELECT MAX(ProcessedSize) FROM \"AWS/SecurityLake\" WHERE Source = '${name}' AND Region = '${local.main_region}'"
          label       = "Size of ${name}"
          period      = 3600
          return_data = true
        }
      }
    } if var.alarms.create && contains(keys(var.alarms.thresholds), key) && !contains(var.alarms.disabled, key)
  }
}
