locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  sse_algorithms = {
    customer_key = "aws:kms"
    aws_key      = "AES256"
  }

  create_bucket = var.existing_table_bucket == null

  bucket_arn     = local.create_bucket ? one(aws_s3tables_table_bucket.this[*].arn) : var.existing_table_bucket.arn
  bucket_name    = local.create_bucket ? one(aws_s3tables_table_bucket.this[*].name) : split("/", var.existing_table_bucket.arn)[1]
  all_table_arns = "${local.bucket_arn}/table/*"

  unreferenced_file_removal = var.unreferenced_file_removal != null ? var.unreferenced_file_removal : {
    enabled           = true
    unreferenced_days = 3
    noncurrent_days   = 10
  }

  namespace_names = {
    for key, namespace in var.namespaces : key => namespace.name == null ? key : namespace.name
  }

  tables = {
    for key, table in var.tables : key => merge(table, {
      name          = table.name == null ? key : table.name
      namespace_key = table.namespace
    })
  }

  table_policy_statements = {
    for key, table in var.tables : key => table.policy_statements if length(table.policy_statements) > 0
  }

  customer_keys = merge(
    { for name, encryption in { bucket = var.encryption } : name => var.kms_key_arn if encryption == "customer_key" },
    { for key, table in var.tables : "table/${key}" => table.kms_key_arn if try(table.encryption == "customer_key", false) },
  )

  key_arns = sort(distinct(values(local.customer_keys)))

  read_bucket_actions = ["s3tables:GetNamespace", "s3tables:GetTableBucket", "s3tables:ListNamespaces", "s3tables:ListTables"]
  read_table_actions  = ["s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMetadataLocation"]

  access = {
    reader = {
      sid            = "Read"
      bucket_actions = local.read_bucket_actions
      table_actions  = local.read_table_actions
    }
    writer = {
      sid            = "Write"
      bucket_actions = concat(["s3tables:CreateNamespace", "s3tables:CreateTable"], local.read_bucket_actions)
      table_actions  = concat(["s3tables:GetChannel", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation"], local.read_table_actions)
    }
  }

  access_policy_json = {
    for level, access in local.access : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid      = "${access.sid}Bucket"
            Effect   = "Allow"
            Action   = sort(access.bucket_actions)
            Resource = [local.bucket_arn]
          },
          {
            Sid      = "${access.sid}Tables"
            Effect   = "Allow"
            Action   = sort(access.table_actions)
            Resource = [local.all_table_arns]
          },
        ],
        [
          for arns in [local.key_arns] : {
            Sid      = "UseKeysTo${access.sid}"
            Effect   = "Allow"
            Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
            Resource = arns
          } if length(arns) > 0
        ],
      )
    })
  }

  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      flatten([
        for label, source in var.replication_sources : [
          {
            Sid       = "Replication${label}Bucket"
            Effect    = "Allow"
            Principal = { AWS = "arn:${split(":", source.role_arn)[1]}:iam::${split(":", source.role_arn)[4]}:root" }
            Action    = ["s3tables:CreateNamespace", "s3tables:CreateTable"]
            Resource  = [local.bucket_arn]
            Condition = { ArnEquals = { "aws:PrincipalArn" = [source.role_arn] } }
          },
          {
            Sid       = "Replication${label}Tables"
            Effect    = "Allow"
            Principal = { AWS = "arn:${split(":", source.role_arn)[1]}:iam::${split(":", source.role_arn)[4]}:root" }
            Action    = ["s3tables:GetTableData", "s3tables:PutTableData", "s3tables:PutTableMaintenanceConfiguration", "s3tables:UpdateTableMetadataLocation"]
            Resource  = [local.all_table_arns]
            Condition = { ArnEquals = { "aws:PrincipalArn" = [source.role_arn] } }
          },
        ]
      ]),
      [
        for sid, statement in var.policy_statements : merge(
          {
            Sid       = sid
            Effect    = "Allow"
            Principal = { AWS = statement.principals }
            Action    = statement.actions
            Resource  = [local.bucket_arn, local.all_table_arns]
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

  destinations        = var.replication == null ? {} : var.replication.destinations
  bucket_destinations = { for label, destination in local.destinations : label => destination if destination.all_tables }
  table_destinations  = { for key, table in var.tables : key => table.replicate_to if table.replicate_to != null }

  create_replication_role = var.replication == null ? false : var.replication.role == null
  replication_role_arn    = var.replication == null ? null : local.create_replication_role ? one(module.replication_role[*].arn) : var.replication.role.arn

  destination_arns     = [for destination in values(local.destinations) : destination.table_bucket_arn]
  destination_key_arns = [for destination in values(local.destinations) : destination.kms_key_arn if destination.kms_key_arn != null]

  replication_role_statements = merge(
    {
      ReadSourceTables = {
        actions    = ["s3tables:GetTable", "s3tables:GetTableData", "s3tables:GetTableMaintenanceConfiguration", "s3tables:GetTableMetadataLocation"]
        resources  = [local.all_table_arns]
        conditions = []
      }
      ListSourceTables = {
        actions    = ["s3tables:ListTables"]
        resources  = [local.bucket_arn]
        conditions = []
      }
      CreateInDestinations = {
        actions    = ["s3tables:CreateNamespace", "s3tables:CreateTable"]
        resources  = local.destination_arns
        conditions = []
      }
      WriteReplicas = {
        actions    = ["s3tables:GetTableData", "s3tables:PutTableData", "s3tables:PutTableMaintenanceConfiguration", "s3tables:UpdateTableMetadataLocation"]
        resources  = [for arn in local.destination_arns : "${arn}/table/*"]
        conditions = []
      }
    },
    {
      for sid, arns in { DecryptSource = local.key_arns } : sid => {
        actions                        = ["kms:Decrypt", "kms:GenerateDataKey"]
        resources                      = arns
        conditions = [
          { test = "StringEquals", variable = "kms:ViaService", values = ["s3.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"] },
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [local.all_table_arns] },
        ]
      } if length(arns) > 0
    },
    {
      for sid, arns in { EncryptReplicas = local.destination_key_arns } : sid => {
        actions                          = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
        resources                        = distinct(arns)
        conditions = [
          { test = "StringEquals", variable = "kms:ViaService", values = distinct([for arn in local.destination_arns : "s3.${split(":", arn)[3]}.${data.aws_partition.current.dns_suffix}"]) },
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:s3:arn", values = [for arn in local.destination_arns : "${arn}/table/*"] },
        ]
      } if length(arns) > 0
    },
  )

  alarm_tables = { for key, table in local.tables : key => table if table.putrows }
  alarm_keys   = [for key, table in var.tables : "${key}_commit_blocked" if try(table.putrows, false)]

  alarms = {
    for key, table in local.alarm_tables : "${key}_commit_blocked" => {
      description         = "S3 Tables cannot commit the rows that PutRows accepted for table ${table.name}. Call GetChannel for the table and fix the cause it names, such as a disabled KMS key or a key policy without putrows.s3tables.amazonaws.com."
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "${key}_commit_blocked", 1)
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      treat_missing_data  = "notBreaching"
      metric_queries = {
        blocked = {
          expression  = "SELECT SUM(PutRowsCommitBlocked) FROM \"AWS/S3/Tables\" WHERE TableBucketName = '${local.bucket_name}' AND Namespace = '${try(local.namespace_names[table.namespace_key], table.namespace_key)}' AND TableName = '${table.name}'"
          label       = "PutRows commits blocked"
          period      = 300
          return_data = true
        }
      }
    } if var.alarms.create && !contains(var.alarms.disabled, "${key}_commit_blocked")
  }
}
