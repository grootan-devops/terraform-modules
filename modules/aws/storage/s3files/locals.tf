locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  bucket_name = split(":::", var.bucket_arn)[1]

  # Objects the file system reads and writes: the whole bucket, or only the configured prefix.
  object_scope = "${var.bucket_arn}/${var.file_system.prefix == null ? "" : var.file_system.prefix}*"

  # Confused-deputy conditions from the AWS trust policy example: only S3 Files file systems in
  # this account and Region may assume the role.
  service_role_trust_conditions = {
    "elasticfilesystem.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:${data.aws_partition.current.partition}:s3files:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:file-system/*"]
    }
  }

  # The service role policy follows the AWS example on the S3 Files prerequisites page. The
  # object action wildcards (s3:DeleteObject*, s3:GetObject*, s3:List*, s3:PutObject*) are AWS's
  # own, because S3 Files uses the versioned variants of those actions. Built with jsonencode so
  # unit tests can inspect it under mock_provider.
  service_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "S3BucketPermissions"
          Effect   = "Allow"
          Action   = ["s3:ListBucket", "s3:ListBucketVersions"]
          Resource = var.bucket_arn
          Condition = {
            StringEquals = {
              "aws:ResourceAccount" = data.aws_caller_identity.current.account_id
            }
          }
        },
        {
          Sid      = "S3ObjectPermissions"
          Effect   = "Allow"
          Action   = ["s3:AbortMultipartUpload", "s3:DeleteObject*", "s3:GetObject*", "s3:List*", "s3:PutObject*"]
          Resource = local.object_scope
          Condition = {
            StringEquals = {
              "aws:ResourceAccount" = data.aws_caller_identity.current.account_id
            }
          }
        },
      ],
      [
        for key_arns in [var.bucket_kms_key_arns] : {
          Sid      = "UseBucketKmsKeysThroughS3"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
          Resource = key_arns
          Condition = {
            StringEquals = {
              "kms:ViaService" = "s3.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"
            }
            StringLike = {
              "kms:EncryptionContext:aws:s3:arn" = [var.bucket_arn, local.object_scope]
            }
          }
        } if length(key_arns) > 0
      ],
      [
        {
          Sid      = "EventBridgeManage"
          Effect   = "Allow"
          Action   = ["events:DeleteRule", "events:DisableRule", "events:EnableRule", "events:PutRule", "events:PutTargets", "events:RemoveTargets"]
          Resource = "arn:${data.aws_partition.current.partition}:events:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:rule/DO-NOT-DELETE-S3-Files*"
          Condition = {
            StringEquals = {
              "events:ManagedBy" = "elasticfilesystem.amazonaws.com"
            }
          }
        },
        {
          Sid      = "EventBridgeRead"
          Effect   = "Allow"
          Action   = ["events:DescribeRule", "events:ListRuleNamesByTarget", "events:ListRules", "events:ListTargetsByRule"]
          Resource = "arn:${data.aws_partition.current.partition}:events:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:rule/*"
        },
      ],
    )
  })

  client_actions = {
    read  = ["s3files:ClientMount"]
    write = ["s3files:ClientMount", "s3files:ClientWrite"]
    root  = ["s3files:ClientMount", "s3files:ClientRootAccess", "s3files:ClientWrite"]
  }

  # Connections through S3 Files Endpoints need the same action under the s3files-endpoint name too.
  endpoint_actions = {
    read  = ["s3files-endpoint:ClientMount"]
    write = ["s3files-endpoint:ClientMount", "s3files-endpoint:ClientWrite"]
    root  = ["s3files-endpoint:ClientMount", "s3files-endpoint:ClientRootAccess", "s3files-endpoint:ClientWrite"]
  }

  # One Allow per client. A client bound to an access point also gets a Deny on every client
  # action through any other access point or without one, so an identity policy cannot widen it.
  file_system_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        for key, client in var.clients : merge(
          {
            Sid    = "Client${key}"
            Effect = "Allow"
            Principal = {
              AWS = client.role_arn
            }
            Action   = concat(local.client_actions[client.access], client.endpoint_access ? local.endpoint_actions[client.access] : [])
            Resource = aws_s3files_file_system.this.arn
          },
          client.access_point_key == null ? {} : {
            Condition = {
              StringEquals = {
                "s3files:AccessPointArn" = aws_s3files_access_point.this[client.access_point_key].arn
              }
            }
          },
        )
      ],
      [
        for key, client in var.clients : {
          Sid    = "DenyClient${key}"
          Effect = "Deny"
          Principal = {
            AWS = client.role_arn
          }
          Action   = concat(local.client_actions.root, local.endpoint_actions.root)
          Resource = aws_s3files_file_system.this.arn
          Condition = {
            StringNotEquals = {
              "s3files:AccessPointArn" = aws_s3files_access_point.this[client.access_point_key].arn
            }
          }
        } if client.access_point_key != null
      ],
    )
  })

  # Identity policies for the caller to attach to mounting roles, one per access level. The
  # mount helper reads large files straight from the bucket, so each grants object reads too.
  client_policies = {
    for level, actions in local.client_actions : level => jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "S3FilesClientAccess"
          Effect   = "Allow"
          Action   = actions
          Resource = aws_s3files_file_system.this.arn
        },
        {
          Sid      = "S3ObjectReadAccess"
          Effect   = "Allow"
          Action   = ["s3:GetObject", "s3:GetObjectVersion"]
          Resource = local.object_scope
        },
        {
          Sid      = "S3BucketListAccess"
          Effect   = "Allow"
          Action   = ["s3:ListBucket"]
          Resource = var.bucket_arn
        },
      ]
    })
  }

  alarm_metrics = {
    export_failures = {
      metric_name = "ExportFailures"
      action      = "files or directories failed export to the bucket and will not be retried. Check the service role, the bucket policy, the bucket KMS key policy and the 1024-byte key limit, then rewrite the affected files."
    }
    import_failures = {
      metric_name = "ImportFailures"
      action      = "objects failed import from the bucket after retries. Check the service role, the bucket policy, the bucket KMS key policy, archived storage classes and object key names that do not map to POSIX paths."
    }
    lost_and_found_files = {
      metric_name = "LostAndFoundFiles"
      action      = "files are in the lost and found directory after a conflicting change in the bucket (the bucket wins). Recover the files from .s3files-lost+found-<file system id> and keep one writer per path."
    }
  }

  alarm_definitions = {
    for key, alarm in local.alarm_metrics : key => {
      description = "S3 Files file system ${local.rendered_name}: at least ${lookup(var.alarms.thresholds, key, 1)} ${alarm.action}"
      namespace   = "AWS/S3/Files"
      metric_name = alarm.metric_name
      dimensions = {
        FileSystemId = aws_s3files_file_system.this.id
      }
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      # The metrics may not be published while there is nothing to report.
      treat_missing_data = "notBreaching"
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}
