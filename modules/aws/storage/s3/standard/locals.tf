locals {
  content_types = {
    css = "text/css", csv = "text/csv", gif = "image/gif", htm = "text/html", html = "text/html", ico = "image/x-icon", jpeg = "image/jpeg", jpg = "image/jpeg",
    js  = "text/javascript", json = "application/json", md = "text/markdown", pdf = "application/pdf", png = "image/png", svg = "image/svg+xml", txt = "text/plain",
    xml = "application/xml", yaml = "application/yaml", yml = "application/yaml", zip = "application/zip",
  }

  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region

  name_suffix = var.bucket_namespace == "account-regional" ? "-${local.account_id}-${local.region}-an" : ""
  bucket_name = "${coalesce(var.bucket_name, local.rendered_name)}${local.name_suffix}"
  short_name  = length(local.rendered_name) > 47 ? "${substr(local.rendered_name, 0, 41)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}

locals {
  bucket_arn = aws_s3_bucket.this.arn

  storage_classes = ["STANDARD_IA", "INTELLIGENT_TIERING", "ONEZONE_IA", "GLACIER_IR", "GLACIER", "DEEP_ARCHIVE"]
  minimum_days    = { STANDARD_IA = 30, ONEZONE_IA = 30, GLACIER_IR = 90, GLACIER = 90 }

  access_actions = {
    read       = ["s3:GetObject", "s3:GetObjectVersion"]
    write      = ["s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
    read_write = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
  }

  tls_statements = [
    {
      Sid       = "HttpsOnly"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [local.bucket_arn, "${local.bucket_arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    },
    {
      Sid       = "MinimumTlsVersion"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [local.bucket_arn, "${local.bucket_arn}/*"]
      Condition = { NumericLessThan = { "s3:TlsVersion" = var.min_tls_version } }
    },
  ]

  public_statements = [
    for public in [var.public_read] : {
      Sid       = "PublicRead"
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = [for path in public.paths : "${local.bucket_arn}/${path}"]
    } if public != null
  ]

  replication_source_statements = flatten([
    for label, source in var.replication_sources : [
      {
        Sid       = "ReplicaFiles${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${split(":", source.role_arn)[4]}:root" }
        Action    = ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags", "s3:ReplicateObjectAnnotation", "s3:ObjectOwnerOverrideToBucketOwner"]
        Resource  = ["${local.bucket_arn}/*"]
        Condition = { ArnEquals = { "aws:PrincipalArn" = source.role_arn } }
      },
      {
        Sid       = "ReplicaBucket${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = "arn:${local.partition}:iam::${split(":", source.role_arn)[4]}:root" }
        Action    = ["s3:GetBucketVersioning", "s3:ListBucket"]
        Resource  = [local.bucket_arn]
        Condition = { ArnEquals = { "aws:PrincipalArn" = source.role_arn } }
      },
    ]
  ])

  custom_statements = [
    for label, statement in var.policy_statements : merge(
      {
        Sid      = label
        Effect   = statement.effect
        Action   = statement.actions
        Resource = [for suffix in statement.resource_suffixes : "${local.bucket_arn}${suffix}"]
        Principal = {
          for type in distinct(statement.principals[*].type) : type => flatten([for principal in statement.principals : principal.identifiers if principal.type == type])
        }
      },
      length(statement.conditions) == 0 ? {} : {
        Condition = {
          for test in distinct(statement.conditions[*].test) : test => {
            for condition in statement.conditions : condition.variable => condition.values if condition.test == test
          }
        }
      },
    )
  ]

  bucket_statements = concat(
    local.tls_statements,
    local.public_statements,
    local.log_statements,
    local.access_point_statements,
    local.replication_source_statements,
    local.custom_statements,
  )

  policy_sids   = local.bucket_statements[*].Sid
  bucket_policy = jsonencode({ Version = "2012-10-17", Statement = local.bucket_statements })
}

locals {
  log_accounts = distinct(concat([local.account_id], sort(var.log_source_accounts)))

  delivery_services = ["cloudfront", "cloudwatch_delivery", "global_accelerator", "network_firewall", "nlb", "route53_resolver", "vpc_flow_logs", "waf"]

  owner_control = { "s3:x-amz-acl" = "bucket-owner-full-control" }

  possible_log_statements = {
    alb = [
      {
        Sid       = "AlbLogs"
        Effect    = "Allow"
        Principal = { Service = "logdelivery.elasticloadbalancing.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = [for account in local.log_accounts : "${local.bucket_arn}/*AWSLogs/${account}/*"]
        Condition = { ArnLike = { "aws:SourceArn" = [for account in local.log_accounts : "arn:${local.partition}:elasticloadbalancing:*:${account}:loadbalancer/*"] } }
      },
    ]

    s3_access_logs = [
      {
        Sid       = "S3AccessLogs"
        Effect    = "Allow"
        Principal = { Service = "logging.s3.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = ["${local.bucket_arn}/*"]
        Condition = {
          StringEquals = { "aws:SourceAccount" = [local.account_id] }
          ArnLike      = { "aws:SourceArn" = ["arn:${local.partition}:s3:::*"] }
        }
      },
    ]

    delivery = [
      {
        Sid       = "LogDeliveryCheck"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = [local.bucket_arn]
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.log_accounts }
          ArnLike      = { "aws:SourceArn" = [for account in local.log_accounts : "arn:${local.partition}:logs:*:${account}:*"] }
        }
      },
      {
        Sid       = "LogDeliveryWrite"
        Effect    = "Allow"
        Principal = { Service = "delivery.logs.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = ["${local.bucket_arn}/*"]
        Condition = {
          StringEquals = merge(local.owner_control, { "aws:SourceAccount" = local.log_accounts })
          ArnLike      = { "aws:SourceArn" = [for account in local.log_accounts : "arn:${local.partition}:logs:*:${account}:*"] }
        }
      },
    ]

    cloudtrail = [
      {
        Sid       = "CloudTrailCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = [local.bucket_arn]
        Condition = { ArnLike = { "aws:SourceArn" = [for account in local.log_accounts : "arn:${local.partition}:cloudtrail:*:${account}:trail/*"] } }
      },
      {
        Sid       = "CloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = [for account in local.log_accounts : "${local.bucket_arn}/*AWSLogs/${account}/*"]
        Condition = {
          StringEquals = local.owner_control
          ArnLike      = { "aws:SourceArn" = [for account in local.log_accounts : "arn:${local.partition}:cloudtrail:*:${account}:trail/*"] }
        }
      },
    ]

    config = [
      {
        Sid       = "ConfigCheck"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = ["s3:GetBucketAcl", "s3:ListBucket"]
        Resource  = [local.bucket_arn]
        Condition = { StringEquals = { "aws:SourceAccount" = local.log_accounts } }
      },
      {
        Sid       = "ConfigWrite"
        Effect    = "Allow"
        Principal = { Service = "config.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = [for account in local.log_accounts : "${local.bucket_arn}/*AWSLogs/${account}/Config/*"]
        Condition = { StringEquals = merge(local.owner_control, { "aws:SourceAccount" = local.log_accounts }) }
      },
    ]

    s3_inventory = [
      {
        Sid       = "S3Inventory"
        Effect    = "Allow"
        Principal = { Service = "s3.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = ["${local.bucket_arn}/*"]
        Condition = {
          StringEquals = merge(local.owner_control, { "aws:SourceAccount" = local.log_accounts })
          ArnLike      = { "aws:SourceArn" = ["arn:${local.partition}:s3:::*"] }
        }
      },
    ]
  }

  log_statement_groups = distinct([for sender in sort(var.log_delivery) : contains(local.delivery_services, sender) ? "delivery" : sender])
  log_statements       = flatten([for group in local.log_statement_groups : local.possible_log_statements[group]])
}

locals {
  access_point_arn_prefix = "arn:${local.partition}:s3:${local.region}:${local.account_id}:accesspoint/${local.rendered_name}"

  access_point_statements = concat(
    [
      for arns in [[for label in keys(var.access_points) : "${local.access_point_arn_prefix}-${label}"]] : {
        Sid       = "AccessPoints"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = "s3:*"
        Resource  = [local.bucket_arn, "${local.bucket_arn}/*"]
        Condition = { StringEquals = { "s3:DataAccessPointArn" = arns } }
      } if length(arns) > 0
    ],
    [
      for label, account in var.access_point_accounts : {
        Sid       = "AccessPointFiles${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = local.access_actions[account.access]
        Resource  = ["${local.bucket_arn}/${account.prefix}*"]
        Condition = { StringEquals = { "s3:DataAccessPointAccount" = account.account_id } }
      }
    ],
    [
      for label, account in var.access_point_accounts : {
        Sid       = "AccessPointList${replace(title(replace(label, "-", " ")), " ", "")}"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = ["s3:ListBucket"]
        Resource  = [local.bucket_arn]
        Condition = merge(
          { StringEquals = { "s3:DataAccessPointAccount" = account.account_id } },
          account.prefix == "" ? {} : { StringLike = { "s3:prefix" = "${account.prefix}*" } },
        )
      } if account.access != "write"
    ],
  )

  access_point_policies = {
    for key, point in var.access_points : key => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          for label, allow in point.allow : {
            Sid       = "Files${replace(title(replace(label, "-", " ")), " ", "")}"
            Effect    = "Allow"
            Principal = { AWS = sort(allow.principal_arns) }
            Action    = local.access_actions[allow.access]
            Resource  = ["${local.access_point_arn_prefix}-${key}/object/${allow.prefix}*"]
          }
        ],
        [
          for label, allow in point.allow : merge(
            {
              Sid       = "List${replace(title(replace(label, "-", " ")), " ", "")}"
              Effect    = "Allow"
              Principal = { AWS = sort(allow.principal_arns) }
              Action    = ["s3:ListBucket"]
              Resource  = ["${local.access_point_arn_prefix}-${key}"]
            },
            allow.prefix == "" ? {} : { Condition = { StringLike = { "s3:prefix" = "${allow.prefix}*" } } },
          ) if allow.access != "write"
        ],
        [
          for label, statement in point.policy_statements : merge(
            {
              Sid      = label
              Effect   = statement.effect
              Action   = statement.actions
              Resource = [for suffix in statement.resource_suffixes : suffix == "" ? "${local.access_point_arn_prefix}-${key}" : "${local.access_point_arn_prefix}-${key}/object${suffix}"]
              Principal = {
                for type in distinct(statement.principals[*].type) : type => flatten([for principal in statement.principals : principal.identifiers if principal.type == type])
              }
            },
            length(statement.conditions) == 0 ? {} : {
              Condition = {
                for test in distinct(statement.conditions[*].test) : test => {
                  for condition in statement.conditions : condition.variable => condition.values if condition.test == test
                }
              }
            },
          )
        ],
      )
    })
  }
}

locals {
  retention_rules = [
    {
      id                             = "retention"
      enabled                        = true
      prefix                         = null
      tags                           = {}
      larger_than_bytes              = null
      smaller_than_bytes             = null
      filters                        = 0
      delete_after_days              = var.retention.delete_after_days
      clean_delete_markers           = var.retention.delete_old_versions_after_days > 0
      delete_old_versions_after_days = var.retention.delete_old_versions_after_days > 0 ? var.retention.delete_old_versions_after_days : null
      keep_old_versions              = var.retention.keep_old_versions
      abort_uploads_after_days       = var.retention.abort_uploads_after_days > 0 ? var.retention.abort_uploads_after_days : null
      move_after_days                = {}
      move_old_versions_after_days   = {}
    },
  ]

  custom_lifecycle_rules = [
    for label, rule in var.lifecycle_rules : merge(rule, {
      id                       = label
      clean_delete_markers     = false
      abort_uploads_after_days = null
      filters                  = length(rule.tags) + length([for value in [rule.prefix, rule.larger_than_bytes, rule.smaller_than_bytes] : value if value != null])
    })
  ]

  lifecycle_rules = concat(
    [for rule in local.retention_rules : rule if rule.delete_after_days != null || rule.delete_old_versions_after_days != null || rule.abort_uploads_after_days != null],
    local.custom_lifecycle_rules,
  )
}

locals {
  full_role_name        = "${local.rendered_name}-s3-replication-${local.region}"
  replication_role_name = length(local.full_role_name) > 64 ? "${substr(local.full_role_name, 0, 58)}-${substr(md5(local.full_role_name), 0, 5)}" : local.full_role_name

  replication_priorities = {
    for index, label in keys(var.replication) : label => var.replication[label].priority == null ? index + 1 : var.replication[label].priority
  }

  replication_statements = merge(
    {
      ReadBucket = {
        actions   = ["s3:GetReplicationConfiguration", "s3:ListBucket"]
        resources = [local.bucket_arn]
      }

      ReadFiles = {
        actions = concat(
          ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl", "s3:GetObjectVersionTagging", "s3:GetObjectVersionAnnotationForReplication"],
          var.object_lock == null ? [] : ["s3:GetObjectRetention", "s3:GetObjectLegalHold"],
        )
        resources = ["${local.bucket_arn}/*"]
      }

      WriteFiles = {
        actions   = ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags", "s3:ReplicateObjectAnnotation"]
        resources = distinct([for rule in values(var.replication) : "${rule.bucket_arn}/${rule.prefix == null ? "" : rule.prefix}*"])
      }
    },
    {
      for sid, arns in { ChangeOwner = distinct([for rule in values(var.replication) : "${rule.bucket_arn}/*" if rule.account_id != null]) } : sid => {
        actions                      = ["s3:ObjectOwnerOverrideToBucketOwner"]
        resources                    = arns
      } if length(arns) > 0
    },
    {
      for sid in var.encryption == "customer_key" ? ["DecryptSource"] : [] : sid => {
        actions   = ["kms:Decrypt"]
        resources = [var.kms_key_arn]
        conditions = [
          { test = "StringEquals", variable = "kms:ViaService", values = ["s3.${local.region}.${data.aws_partition.current.dns_suffix}"] },
          { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [local.bucket_arn, "${local.bucket_arn}/*"] },
        ]
      }
    },
    {
      for label, rule in var.replication : "EncryptTarget${replace(title(replace(label, "-", " ")), " ", "")}" => {
        actions   = ["kms:Encrypt", "kms:Decrypt"]
        resources = [rule.kms_key_arn]
        conditions = [
          { test = "StringEquals", variable = "kms:ViaService", values = ["s3.${split(":", rule.kms_key_arn)[3]}.${data.aws_partition.current.dns_suffix}"] },
          { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [rule.bucket_arn, "${rule.bucket_arn}/*"] },
        ]
      } if var.encryption == "customer_key"
    },
  )
}

locals {
  eventbridge = var.notifications.eventbridge || var.backup != null

  alert_events = {
    replication_failed = "s3:Replication:OperationFailedReplication"
    replication_late   = "s3:Replication:OperationMissedThreshold"
  }

  notification_topics = merge(var.notifications.topics, {
    for label, alert in var.alerts : "alert-${label}" => {
      arn    = alert.sns_topic_arn
      events = [for event in sort(alert.events) : local.alert_events[event]]
      prefix = null
      suffix = null
    } if alert.enabled
  })
}

locals {
  enabled_alarm_keys = setsubtract(var.alarms.create ? keys(local.possible_alarms) : [], var.alarms.disabled)
  request_metrics    = length([for key in local.enabled_alarm_keys : key if contains(["server_errors", "client_errors", "first_byte_latency"], key) && (local.possible_alarms[key].default != null || contains(keys(var.alarms.thresholds), key))]) > 0

  alarms = {
    for key in local.enabled_alarm_keys : key => merge(local.possible_alarms[key].settings, {
      description = "${local.possible_alarms[key].problem} Threshold: ${lookup(var.alarms.thresholds, key, local.possible_alarms[key].default)}."
      threshold   = lookup(var.alarms.thresholds, key, local.possible_alarms[key].default) / local.possible_alarms[key].divide_by
    }) if local.possible_alarms[key].default != null || contains(keys(var.alarms.thresholds), key)
  }

  storage_types = {
    standard       = "StandardStorage"
    standard_ia    = "StandardIAStorage"
    one_zone_ia    = "OneZoneIAStorage"
    tiering_fa     = "IntelligentTieringFAStorage"
    tiering_ia     = "IntelligentTieringIAStorage"
    tiering_aia    = "IntelligentTieringAIAStorage"
    glacier_ir     = "GlacierInstantRetrievalStorage"
    glacier        = "GlacierStorage"
    glacier_deep_a = "DeepArchiveStorage"
  }

  possible_alarms = merge(
    {
      server_errors = {
        default   = 5
        divide_by = 100
        problem   = "S3 answers more requests to the bucket ${aws_s3_bucket.this.bucket} with an error of its own (5xx) than normal, in percent. Retry with waiting times, spread the requests over more prefixes, and look at the AWS Health Dashboard."
        settings = {
          namespace           = "AWS/S3"
          metric_name         = "5xxErrors"
          dimensions          = { BucketName = aws_s3_bucket.this.bucket, FilterId = "EntireBucket" }
          statistic           = "Average"
          period              = 300
          comparison_operator = "GreaterThanThreshold"
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
          metric_queries      = null
        }
      }

      client_errors = {
        default   = 25
        divide_by = 100
        problem   = "S3 refuses more requests to the bucket ${aws_s3_bucket.this.bucket} (4xx) than normal, in percent. Look for a changed policy, role or key, and for an app that asks for files that do not exist."
        settings = {
          namespace           = "AWS/S3"
          metric_name         = "4xxErrors"
          dimensions          = { BucketName = aws_s3_bucket.this.bucket, FilterId = "EntireBucket" }
          statistic           = "Average"
          period              = 300
          comparison_operator = "GreaterThanThreshold"
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
          metric_queries      = null
        }
      }

      first_byte_latency = {
        default   = null
        divide_by = 1
        problem   = "The slowest 1% of the requests to the bucket ${aws_s3_bucket.this.bucket} wait longer for the first byte than expected, in milliseconds. Look at the size and number of the requests, and at the AWS Health Dashboard."
        settings = {
          namespace           = "AWS/S3"
          metric_name         = "FirstByteLatency"
          dimensions          = { BucketName = aws_s3_bucket.this.bucket, FilterId = "EntireBucket" }
          extended_statistic  = "p99"
          period              = 300
          comparison_operator = "GreaterThanThreshold"
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
          metric_queries      = null
        }
      }

      bucket_size = {
        default   = null
        divide_by = 1
        problem   = "The bucket ${aws_s3_bucket.this.bucket} is larger than expected, in GiB, with old versions. Look for an app that writes too much, and set retention or lifecycle_rules."
        settings = {
          comparison_operator = "GreaterThanThreshold"
          evaluation_periods  = 1
          treat_missing_data  = "ignore"
          metric_queries = merge(
            { size = { expression = "SUM(METRICS()) / 1073741824", label = "Size in GiB", return_data = true } },
            {
              for id, type in local.storage_types : id => {
                namespace   = "AWS/S3"
                metric_name = "BucketSizeBytes"
                dimensions  = { BucketName = aws_s3_bucket.this.bucket, StorageType = type }
                stat        = "Average"
                period      = 86400
              }
            },
          )
        }
      }
    },
    {
      for label, rule in var.replication : "${label}_replication_failed" => {
        default   = 1
        divide_by = 1
        problem   = "Files of the bucket ${aws_s3_bucket.this.bucket} were not copied to ${split(":::", rule.bucket_arn)[1]}. Look at the replication status of the files, the policy of the target and both keys. S3 does not try again: copy them with S3 Batch Replication."
        settings = {
          namespace           = "AWS/S3"
          metric_name         = "OperationsFailedReplication"
          dimensions          = { SourceBucket = aws_s3_bucket.this.bucket, DestinationBucket = split(":::", rule.bucket_arn)[1], RuleId = label }
          statistic           = "Sum"
          period              = 300
          comparison_operator = "GreaterThanOrEqualToThreshold"
          evaluation_periods  = 1
          treat_missing_data  = "ignore"
          metric_queries      = null
        }
      } if rule.metrics || rule.time_control
    },
  )

  access_grants_service  = "access-grants.s3.${data.aws_partition.current.dns_suffix}"
  access_grants_accesses = distinct(try([for grant in values(var.access_grants.grants) : grant.access], []))
  access_grants_instance = try(var.access_grants.instance_arn, "")

  access_grants_limits = [
    { test = "StringEquals", variable = "aws:ResourceAccount", values = [local.account_id] },
    { test = "ArnEquals", variable = "s3:AccessGrantsInstanceArn", values = [local.access_grants_instance] },
  ]

  access_grants_statements = merge(
    {
      ListFiles = {
        actions    = ["s3:ListBucket"]
        resources  = [aws_s3_bucket.this.arn]
        conditions = local.access_grants_limits
      }
    },
    { for sid in ["ReadFiles"] : sid => {
      actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListMultipartUploadParts"]
      resources  = ["${aws_s3_bucket.this.arn}/*"]
      conditions = local.access_grants_limits
    } if length(setintersection(local.access_grants_accesses, ["read", "read_write"])) > 0 },
    { for sid in ["WriteFiles"] : sid => {
      actions    = ["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:PutObject"]
      resources  = ["${aws_s3_bucket.this.arn}/*"]
      conditions = local.access_grants_limits
    } if length(setintersection(local.access_grants_accesses, ["write", "read_write"])) > 0 },
    { for sid in ["UseKey"] : sid => {
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = [var.kms_key_arn]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"] }]
    } if var.encryption == "customer_key" },
  )
}

locals {
  role_policy_json = {
    for level in ["reader", "writer"] : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid      = "ListFiles"
            Effect   = "Allow"
            Action   = ["s3:GetBucketLocation", "s3:ListBucket", "s3:ListBucketMultipartUploads"]
            Resource = [aws_s3_bucket.this.arn]
          },
          {
            Sid      = "UseFiles"
            Effect   = "Allow"
            Action   = concat(["s3:GetObject"], level == "writer" ? ["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:ListMultipartUploadParts", "s3:PutObject"] : [])
            Resource = ["${aws_s3_bucket.this.arn}/*"]
          },
        ],
        [for sid in var.encryption == "customer_key" ? ["UseKey"] : [] : {
          Sid       = sid
          Effect    = "Allow"
          Action    = concat(["kms:Decrypt"], level == "writer" ? ["kms:GenerateDataKey"] : [])
          Resource  = [var.kms_key_arn]
          Condition = { StringEquals = { "kms:ViaService" = ["s3.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"] } }
        }],
      )
    })
  }
}
