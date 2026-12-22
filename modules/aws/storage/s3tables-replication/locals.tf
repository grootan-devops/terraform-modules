locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  source_bucket_name = split("/", var.source_table_bucket_arn)[1]

  source_kms_key_arns = sort(distinct(concat([data.aws_kms_key.this.arn], tolist(var.role.source_kms_key_arns))))

  destination_bucket_arns = sort([for destination in values(var.destinations) : destination.table_bucket_arn])

  # Role permissions from the S3 Tables replication setup guide: read the source tables, create
  # namespaces and tables in each destination, write replica tables, and use the source and
  # destination keys through S3 only, for table objects in the matching bucket.
  replication_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid    = "ReadSourceTables"
          Effect = "Allow"
          Action = [
            "s3tables:GetTable",
            "s3tables:GetTableData",
            "s3tables:GetTableMaintenanceConfiguration",
            "s3tables:GetTableMetadataLocation",
          ]
          Resource = "${var.source_table_bucket_arn}/table/*"
        },
        {
          Sid      = "ListSourceTables"
          Effect   = "Allow"
          Action   = ["s3tables:ListTables"]
          Resource = var.source_table_bucket_arn
        },
        {
          Sid    = "CreateReplicaTables"
          Effect = "Allow"
          Action = [
            "s3tables:CreateNamespace",
            "s3tables:CreateTable",
          ]
          Resource = local.destination_bucket_arns
        },
        {
          Sid    = "WriteReplicaTables"
          Effect = "Allow"
          Action = [
            "s3tables:GetTableData",
            "s3tables:PutTableData",
            "s3tables:PutTableMaintenanceConfiguration",
            "s3tables:UpdateTableMetadataLocation",
          ]
          Resource = [for arn in local.destination_bucket_arns : "${arn}/table/*"]
        },
        {
          Sid    = "UseSourceKeys"
          Effect = "Allow"
          Action = [
            "kms:Decrypt",
            "kms:GenerateDataKey",
          ]
          Resource = local.source_kms_key_arns
          Condition = {
            StringLike = {
              "kms:ViaService" = "s3.${split(":", var.source_table_bucket_arn)[3]}.${data.aws_partition.current.dns_suffix}"
            }
            ArnLike = {
              "kms:EncryptionContext:aws:s3:arn" = "${var.source_table_bucket_arn}/table/*"
            }
          }
        },
      ],
      [
        for key, destination in var.destinations : {
          Sid    = "UseDestinationKey${key}"
          Effect = "Allow"
          Action = [
            "kms:Decrypt",
            "kms:Encrypt",
            "kms:GenerateDataKey",
          ]
          Resource = destination.kms_key_arn
          Condition = {
            StringLike = {
              "kms:ViaService" = "s3.${split(":", destination.table_bucket_arn)[3]}.${data.aws_partition.current.dns_suffix}"
            }
            ArnLike = {
              "kms:EncryptionContext:aws:s3:arn" = "${destination.table_bucket_arn}/table/*"
            }
          }
        }
      ],
    )
  })

  replication_failed_threshold = lookup(var.alarms.thresholds, "replication_failed", 1)

  # TableReplicationFailed is published in the source Region and account, per table, namespace and
  # bucket and per destination. Metrics Insights over every series for the source bucket reports
  # the worst one, so one alarm covers every destination and every table.
  alarm_definitions = {
    replication_failed = {
      description         = "S3 Tables replication from table bucket ${local.source_bucket_name} is failing for at least one table and destination. Call GetTableReplicationStatus on the source tables to read the failure message; check the replication role, its KMS permissions and the destination bucket policy."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.replication_failed_threshold
      evaluation_periods  = 1
      # The metric reports 0 while replication succeeds. Missing data means replication metrics are
      # off, so the alarm stays INSUFFICIENT_DATA instead of reporting OK.
      treat_missing_data = "missing"
      metric_queries = {
        failed = {
          expression  = "SELECT MAX(\"TableReplicationFailed\") FROM \"AWS/S3/Tables\" WHERE \"SourceRegion\" = '${split(":", var.source_table_bucket_arn)[3]}' AND \"TableBucketName\" = '${local.source_bucket_name}'"
          label       = "TableReplicationFailed"
          period      = 300
          return_data = true
        }
      }
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}
