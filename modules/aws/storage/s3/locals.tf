locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  # Bucket names share one global namespace. An 8-character MD5 of the account and Region makes
  # the rendered name unique per account and Region and keeps it deterministic (standard 12).
  name_hash   = substr(md5("${local.account_id}-${local.region}"), 0, 8)
  bucket_name = var.bucket.name_override != null ? var.bucket.name_override : "${local.rendered_name}-${local.name_hash}"

  # Built from names and data sources rather than aws_s3_bucket.this.arn, so the policy JSON
  # is known at plan and no resource waits on the bucket's computed attributes.
  bucket_arn  = "arn:${local.partition}:s3:::${local.bucket_name}"
  kms_key_arn = data.aws_kms_key.this.arn

  # S3 event types that a queue, topic or function configuration accepts (s3:TestEvent is sent
  # by S3 itself and cannot be subscribed to).
  notification_event_types = [
    "s3:ObjectCreated:*",
    "s3:ObjectCreated:Put",
    "s3:ObjectCreated:Post",
    "s3:ObjectCreated:Copy",
    "s3:ObjectCreated:CompleteMultipartUpload",
    "s3:MultipartUpload:*",
    "s3:MultipartUpload:PartUploaded",
    "s3:MultipartUpload:PartCopied",
    "s3:MultipartUpload:Aborted",
    "s3:ObjectRemoved:*",
    "s3:ObjectRemoved:Delete",
    "s3:ObjectRemoved:DeleteMarkerCreated",
    "s3:ObjectRestore:*",
    "s3:ObjectRestore:Post",
    "s3:ObjectRestore:Completed",
    "s3:ObjectRestore:Delete",
    "s3:ReducedRedundancyLostObject",
    "s3:Replication:*",
    "s3:Replication:OperationFailedReplication",
    "s3:Replication:OperationMissedThreshold",
    "s3:Replication:OperationReplicatedAfterThreshold",
    "s3:Replication:OperationNotTracked",
    "s3:LifecycleExpiration:*",
    "s3:LifecycleExpiration:Delete",
    "s3:LifecycleExpiration:DeleteMarkerCreated",
    "s3:LifecycleTransition",
    "s3:IntelligentTiering",
    "s3:ObjectTagging:*",
    "s3:ObjectTagging:Put",
    "s3:ObjectTagging:Delete",
    "s3:ObjectAcl:Put",
    "s3:ObjectAnnotation:*",
    "s3:ObjectAnnotation:Put",
    "s3:ObjectAnnotation:Delete",
    "s3:ObjectRetention:Put",
  ]

  # Built with jsonencode rather than aws_iam_policy_document so the rendered policy is plain data
  # that unit tests can inspect under mock_provider.
  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid       = "DenyInsecureTransport"
          Effect    = "Deny"
          Principal = "*"
          Action    = "s3:*"
          Resource = [
            local.bucket_arn,
            "${local.bucket_arn}/*",
          ]
          Condition = {
            Bool = {
              "aws:SecureTransport" = "false"
            }
          }
        },
        {
          Sid       = "DenyOutdatedTls"
          Effect    = "Deny"
          Principal = "*"
          Action    = "s3:*"
          Resource = [
            local.bucket_arn,
            "${local.bucket_arn}/*",
          ]
          Condition = {
            NumericLessThan = {
              "s3:TlsVersion" = "1.2"
            }
          }
        },
        # Both conditions must hold: a request that sends no encryption header is not denied and
        # gets the bucket default (the caller's key); one that names another algorithm is denied.
        {
          Sid       = "DenyUnexpectedEncryptionAlgorithm"
          Effect    = "Deny"
          Principal = "*"
          Action    = "s3:PutObject"
          Resource  = "${local.bucket_arn}/*"
          Condition = {
            StringNotEquals = {
              "s3:x-amz-server-side-encryption" = var.encryption.sse_algorithm
            }
            Null = {
              "s3:x-amz-server-side-encryption" = "false"
            }
          }
        },
        # A request that names a KMS key must name this bucket's key by its full ARN.
        {
          Sid       = "DenyUnexpectedKmsKey"
          Effect    = "Deny"
          Principal = "*"
          Action    = "s3:PutObject"
          Resource  = "${local.bucket_arn}/*"
          Condition = {
            StringNotEquals = {
              "s3:x-amz-server-side-encryption-aws-kms-key-id" = local.kms_key_arn
            }
            Null = {
              "s3:x-amz-server-side-encryption-aws-kms-key-id" = "false"
            }
          }
        },
      ],
      [
        for key, statement in var.policy_statements : merge(
          {
            Sid    = key
            Effect = statement.effect
            Principal = {
              for type, identifiers in { for principal in statement.principals : principal.type => principal.identifiers... } :
              type => distinct(flatten(identifiers))
            }
            Action   = statement.actions
            Resource = [for suffix in statement.resource_suffixes : "${local.bucket_arn}${suffix}"]
          },
          length(statement.conditions) == 0 ? {} : {
            Condition = {
              for test in distinct([for condition in statement.conditions : condition.test]) : test => {
                for variable, values in { for condition in statement.conditions : condition.variable => condition.values... if condition.test == test } :
                variable => distinct(flatten(values))
              }
            }
          },
        )
      ],
    )
  })

  # The built-in rule aborts incomplete multipart uploads for every object, so their parts do
  # not keep accruing storage.
  lifecycle_rules = merge(
    var.lifecycle_configuration.abort_incomplete_multipart_upload_days > 0 ? {
      "abort-incomplete-multipart-uploads" = {
        enabled = true
        filter = {
          prefix                   = null
          tags                     = {}
          object_size_greater_than = null
          object_size_less_than    = null
        }
        abort_incomplete_multipart_upload_days = var.lifecycle_configuration.abort_incomplete_multipart_upload_days
        expiration                             = null
        transitions                            = []
        noncurrent_version_expiration          = null
        noncurrent_version_transitions         = []
      }
    } : {},
    var.lifecycle_configuration.rules,
  )

  logging_target_prefix = var.logging.s3 == null ? null : coalesce(var.logging.s3.target_prefix, "${local.bucket_name}/")

  replication_rules = var.replication.create ? var.replication.rules : {}

  # Destination Region comes from the replica key ARN (field 3); S3 encrypts replicas in the
  # destination Region with that key.
  replication_destinations = {
    for key, rule in local.replication_rules : key => {
      bucket_arn  = rule.destination_bucket_arn
      bucket_name = split(":::", rule.destination_bucket_arn)[1]
      key_region  = split(":", rule.replica_kms_key_arn)[3]
    }
  }

  # Least privilege per the S3 replication guide: read the source versions, replicate into each
  # destination, decrypt with the source key and encrypt with each replica key. KMS use is limited
  # to calls made through S3 for the bucket in question; the encryption context is the object ARN,
  # or the bucket ARN when an S3 Bucket Key is on, so both are listed.
  replication_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "ReadSourceBucket"
          Effect   = "Allow"
          Action   = ["s3:GetReplicationConfiguration", "s3:ListBucket"]
          Resource = local.bucket_arn
        },
        {
          Sid      = "ReadSourceObjectVersions"
          Effect   = "Allow"
          Action   = ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl", "s3:GetObjectVersionTagging"]
          Resource = "${local.bucket_arn}/*"
        },
        {
          Sid      = "ReplicateToDestinations"
          Effect   = "Allow"
          Action   = ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags"]
          Resource = sort(distinct([for destination in values(local.replication_destinations) : "${destination.bucket_arn}/*"]))
        },
        {
          Sid      = "DecryptSourceObjects"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = local.kms_key_arn
          Condition = {
            StringEquals = {
              "kms:ViaService" = "s3.${local.region}.amazonaws.com"
            }
            StringLike = {
              "kms:EncryptionContext:aws:s3:arn" = [
                local.bucket_arn,
                "${local.bucket_arn}/*",
              ]
            }
          }
        },
      ],
      [
        for key, rule in local.replication_rules : {
          Sid      = "EncryptReplicas${replace(title(replace(key, "_", " ")), " ", "")}"
          Effect   = "Allow"
          Action   = ["kms:Encrypt", "kms:Decrypt"]
          Resource = rule.replica_kms_key_arn
          Condition = {
            StringEquals = {
              "kms:ViaService" = "s3.${local.replication_destinations[key].key_region}.amazonaws.com"
            }
            StringLike = {
              "kms:EncryptionContext:aws:s3:arn" = [
                rule.destination_bucket_arn,
                "${rule.destination_bucket_arn}/*",
              ]
            }
          }
        }
      ],
      [
        for destinations in [sort(distinct([for key, rule in local.replication_rules : "${rule.destination_bucket_arn}/*" if rule.destination_account_id != null]))] : {
          Sid      = "ChangeReplicaOwner"
          Effect   = "Allow"
          Action   = ["s3:ObjectOwnerOverrideToBucketOwner"]
          Resource = destinations
        } if length(destinations) > 0
      ],
    )
  })

  alarm_thresholds = merge(
    {
      bucket_5xx_error_rate = 0.05
      bucket_4xx_error_rate = 0.25
    },
    {
      for key, rule in local.replication_rules : "replication_failed_${key}" => 1
    },
    var.alarms.thresholds,
  )

  # FilterId is the name of the request-metrics configuration in request_metrics.tf.
  request_metrics_filter_id = "EntireBucket"

  alarm_definitions = merge(
    {
      bucket_5xx_error_rate = {
        description = "At least ${local.alarm_thresholds.bucket_5xx_error_rate * 100}% of requests to S3 bucket ${local.bucket_name} returned a 5xx server error in 3 consecutive 5-minute periods. Check that clients retry with exponential backoff, spread load across prefixes to avoid 503 SlowDown, and check the AWS Health Dashboard for S3 events in this Region."
        namespace   = "AWS/S3"
        metric_name = "5xxErrors"
        dimensions = {
          BucketName = local.bucket_name
          FilterId   = local.request_metrics_filter_id
        }
        statistic           = "Average"
        period              = 300
        evaluation_periods  = 3
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.bucket_5xx_error_rate
        # Request metrics are reported only while the bucket receives requests.
        treat_missing_data = "notBreaching"
      }
      bucket_4xx_error_rate = {
        description = "At least ${local.alarm_thresholds.bucket_4xx_error_rate * 100}% of requests to S3 bucket ${local.bucket_name} returned a 4xx client error in 3 consecutive 5-minute periods. Check CloudTrail data events or server access logs for AccessDenied (missing IAM or KMS permissions, the TLS deny, or a PutObject that names another algorithm or key) and NoSuchKey from clients."
        namespace   = "AWS/S3"
        metric_name = "4xxErrors"
        dimensions = {
          BucketName = local.bucket_name
          FilterId   = local.request_metrics_filter_id
        }
        statistic           = "Average"
        period              = 300
        evaluation_periods  = 3
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.bucket_4xx_error_rate
        treat_missing_data  = "notBreaching"
      }
    },
    {
      for key, rule in local.replication_rules : "replication_failed_${key}" => {
        description = "At least ${local.alarm_thresholds["replication_failed_${key}"]} replication operations of rule ${key} from ${local.bucket_name} to ${local.replication_destinations[key].bucket_name} failed in 5 minutes. Subscribe to s3:Replication:OperationFailedReplication events for the failure reason; check the replication role's S3 and KMS permissions, the destination bucket policy and versioning, and the replica key policy."
        namespace   = "AWS/S3"
        metric_name = "OperationsFailedReplication"
        dimensions = {
          SourceBucket      = local.bucket_name
          DestinationBucket = local.replication_destinations[key].bucket_name
          RuleId            = key
        }
        statistic           = "Sum"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds["replication_failed_${key}"]
        # AWS asks for missing data to be ignored on replication metric alarms.
        treat_missing_data = "ignore"
      } if rule.enabled && rule.metrics_enabled
    },
  )

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}

  request_metrics_enabled = length(setintersection(keys(local.alarms), ["bucket_5xx_error_rate", "bucket_4xx_error_rate"])) > 0
}
