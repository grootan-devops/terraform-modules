locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.region
  account_id  = data.aws_caller_identity.current.account_id
  own_prefix  = var.prefix == null ? "" : var.prefix
  own_objects = "${var.bucket_arn}/${local.own_prefix}*"
  has_keys    = var.encryption == "customer_key" || length(var.bucket_kms_key_arns) > 0
  bucket_keys = concat(var.encryption == "customer_key" ? [var.kms_key_arn] : [], var.bucket_kms_key_arns)

  sync_role_arn = var.sync_role.role == null ? one(module.sync_role[*].arn) : var.sync_role.role.arn

  sync_statements = merge(
    {
      ListBucket = {
        actions    = ["s3:ListBucket", "s3:ListBucketVersions"]
        resources  = [var.bucket_arn]
        conditions = [{ test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] }]
      }
      SyncFiles = {
        actions    = ["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:DeleteObjectTagging", "s3:DeleteObjectVersion", "s3:DeleteObjectVersionTagging", "s3:GetObject", "s3:GetObjectAttributes", "s3:GetObjectTagging", "s3:GetObjectVersion", "s3:GetObjectVersionAttributes", "s3:GetObjectVersionTagging", "s3:ListMultipartUploadParts", "s3:PutObject", "s3:PutObjectTagging", "s3:PutObjectVersionTagging"]
        resources  = [local.own_objects]
        conditions = [{ test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] }]
      }
      ManageChangeRule = {
        actions    = ["events:DeleteRule", "events:DisableRule", "events:EnableRule", "events:PutRule", "events:PutTargets", "events:RemoveTargets"]
        resources  = ["arn:${local.partition}:events:${local.region}:${local.account_id}:rule/DO-NOT-DELETE-S3-Files*"]
        conditions = [{ test = "StringEquals", variable = "events:ManagedBy", values = ["elasticfilesystem.amazonaws.com"] }]
      }
      ReadRules = {
        actions    = ["events:DescribeRule", "events:ListRuleNamesByTarget", "events:ListRules", "events:ListTargetsByRule"]
        resources  = ["arn:${local.partition}:events:${local.region}:${local.account_id}:rule/*"]
        conditions = []
      }
    },
    { for name in ["UseBucketKeys"] : name => {
      actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      resources = local.bucket_keys
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["s3.${local.region}.${data.aws_partition.current.dns_suffix}"] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [var.bucket_arn, "${var.bucket_arn}/*"] },
      ]
    } if local.has_keys }
  )

  load_triggers = { folder = "ON_DIRECTORY_FIRST_ACCESS", file = "ON_FILE_ACCESS" }

  cache_rules = merge(
    { (local.own_prefix) = { max_bytes = var.cache.max_bytes, load_on = var.cache.load_on } },
    { for folder, rule in var.cache.folders : "${local.own_prefix}${folder}" => { max_bytes = rule.max_bytes, load_on = rule.load_on } },
  )

  client_namespaces = var.allow_outside_vpc ? ["s3files", "s3files-endpoint"] : ["s3files"]

  client_actions = {
    for label, client in var.clients : label => concat(
      var.allow_outside_vpc ? ["s3files:CreateMountSession"] : [],
      flatten([for namespace in local.client_namespaces : [
        for action in concat(["ClientMount"], client.write ? ["ClientWrite"] : [], client.root ? ["ClientRootAccess"] : []) : "${namespace}:${action}"
      ]]),
    )
  }

  every_client_action = flatten([for namespace in ["s3files", "s3files-endpoint"] : [for action in ["ClientMount", "ClientWrite", "ClientRootAccess"] : "${namespace}:${action}"]])

  policy_statements = concat(
    [for refused in [!var.allow_outside_vpc] : {
      Sid       = "OnlyFromTheVpc"
      Effect    = "Deny"
      Principal = { AWS = ["*"] }
      Action    = [for action in local.every_client_action : action if startswith(action, "s3files-endpoint:")]
      Resource  = aws_s3files_file_system.this.arn
      Condition = {}
    } if refused],
    [for blocked in [length(var.blocked_role_arns) > 0] : {
      Sid       = "BlockedRoles"
      Effect    = "Deny"
      Principal = { AWS = var.blocked_role_arns }
      Action    = local.every_client_action
      Resource  = aws_s3files_file_system.this.arn
      Condition = {}
    } if blocked],
    flatten([for label, client in var.clients : [
      for effect in length(client.access_points) > 0 ? ["Allow", "Deny"] : ["Allow"] : {
        Sid       = "${effect}${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = effect
        Principal = { AWS = client.role_arns }
        Action    = effect == "Deny" ? local.every_client_action : [for action in local.client_actions[label] : action if action != "s3files:CreateMountSession"]
        Resource  = aws_s3files_file_system.this.arn
        Condition = length(client.access_points) == 0 ? {} : {
          (effect == "Allow" ? "StringEquals" : "StringNotEquals") = { "s3files:AccessPointArn" = [for point in client.access_points : aws_s3files_access_point.this[point].arn] }
        }
      }
    ]]),
    [for label, client in var.clients : {
      Sid       = "Session${replace(title(replace(label, "-", " ")), " ", "")}"
      Effect    = "Allow"
      Principal = { AWS = client.role_arns }
      Action    = ["s3files:CreateMountSession"]
      Resource  = aws_s3files_file_system.this.arn
      Condition = {}
    } if var.allow_outside_vpc],
  )

  has_policy = !var.allow_outside_vpc || length(var.clients) > 0 || length(var.blocked_role_arns) > 0

  access_policy_json = {
    for level, actions in { reader = ["ClientMount"], writer = ["ClientMount", "ClientWrite"] } : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = "UseFileSystem"
          Effect   = "Allow"
          Action   = concat(var.allow_outside_vpc ? ["s3files:CreateMountSession"] : [], flatten([for namespace in local.client_namespaces : [for action in actions : "${namespace}:${action}"]]))
          Resource = [aws_s3files_file_system.this.arn]
        }],
        [
          { Sid = "ReadBigFilesFromBucket", Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion"], Resource = [local.own_objects] },
          { Sid = "ListBucket", Effect = "Allow", Action = ["s3:ListBucket"], Resource = [var.bucket_arn] },
        ],
        [for name in ["DecryptFiles"] : {
          Sid       = name
          Effect    = "Allow"
          Action    = ["kms:Decrypt"]
          Resource  = local.bucket_keys
          Condition = { StringEquals = { "kms:ViaService" = "s3.${local.region}.${data.aws_partition.current.dns_suffix}" } }
        } if local.has_keys],
      )
    })
  }

  alarm_catalog = {
    import_failures = { metric = "ImportFailures", statistic = "Sum", threshold = 1, periods = 1, text = "Files of the bucket could not be read into ${local.rendered_name}. Look at the rights of the sync role, the bucket policy and the KMS key." }
    export_failures = { metric = "ExportFailures", statistic = "Sum", threshold = 1, periods = 1, text = "Changed files of ${local.rendered_name} did not get to the bucket, and AWS does not try again. Look at the rights of the sync role, the KMS key and the length of the paths, then save the files again." }
    import_late     = { metric = "ImportAge", statistic = "Maximum", threshold = 3600, periods = 3, text = "${local.rendered_name} is late with changes of the bucket, so apps see old files. Look for many changes at once." }
    export_late     = { metric = "ExportAge", statistic = "Maximum", threshold = 3600, periods = 3, text = "The bucket is late with changes of ${local.rendered_name}. New files are not in the bucket yet. Look for a renamed big folder or many changes at once." }
    lost_files      = { metric = "LostAndFoundFiles", statistic = "Maximum", threshold = 1, periods = 1, text = "A file of ${local.rendered_name} was changed here and in the bucket at the same time. The one of the bucket won, the other is in .s3files-lost+found-<id>. Copy it back or delete it." }
    stored_bytes    = { metric = "StorageBytes", statistic = "Maximum", threshold = 1000000000000, periods = 1, text = "The fast storage of ${local.rendered_name} has grown over the size you expect. Lower cache.max_bytes or cache.unused_days, or raise the threshold." }
  }

  alarm_keys = keys(local.alarm_catalog)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.text
      namespace           = "AWS/S3/Files"
      metric_name         = alarm.metric
      dimensions          = { FileSystemId = aws_s3files_file_system.this.id }
      statistic           = alarm.statistic
      period              = key == "stored_bytes" ? 900 : 300
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.periods
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
