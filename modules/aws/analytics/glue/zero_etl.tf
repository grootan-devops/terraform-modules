locals {
  zero_etl_targets = {
    for label, target in var.zero_etl : label => {
      arn    = target.database == null ? "${local.glue_arn}:catalog/s3tablescatalog/${element(split("/", target.table_bucket.arn), 1)}" : "${local.glue_arn}:database/${aws_glue_catalog_database.this[target.database].name}"
      folder = target.database == null ? null : trimprefix(var.databases[target.database].location, "s3://")
      keys   = distinct(concat(local.own_keys, target.kms_key_arns))
    }
  }

  own_zero_etl_roles = { for label, target in var.zero_etl : label => target if target.role == null }
  zero_etl_role_arns = { for label, target in var.zero_etl : label => target.role == null ? module.zero_etl_roles[label].arn : target.role.arn }

  zero_etl_sources = merge([
    for label, target in var.zero_etl : {
      for name, source in target.sources : "${label}/${name}" => merge(source, { target = label, name = "${local.rendered_name}-${label}-${name}" })
    }
  ]...)

  zero_etl_connections = toset([for source in values(local.zero_etl_sources) : source.connection if source.connection != null])

  zero_etl_connection_arns = {
    for name in local.zero_etl_connections : name => contains(keys(var.connections), name) ? aws_glue_connection.this[name].arn : "${local.glue_arn}:connection/${name}"
  }

  zero_etl_log_arn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws-glue/zeroETL-integrations/*"

  zero_etl_statements = {
    for label, target in local.own_zero_etl_roles : label => merge(
      {
        WriteLogs = {
          effect     = "Allow"
          actions    = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
          resources  = [local.zero_etl_log_arn]
          conditions = []
        }
        WriteMetrics = {
          effect     = "Allow"
          actions    = ["cloudwatch:PutMetricData"]
          resources  = ["*"]
          conditions = [{ test = "StringEquals", variable = "cloudwatch:namespace", values = ["AWS/Glue/ZeroETL"] }]
        }
      },
      { for sid in ["ListBucket"] : sid => {
        effect     = "Allow"
        actions    = ["s3:ListBucket"]
        resources  = ["${local.s3_arn}${split("/", local.zero_etl_targets[label].folder)[0]}"]
        conditions = []
      } if target.database != null },
      { for sid in ["WriteFiles"] : sid => {
        effect     = "Allow"
        actions    = ["s3:DeleteObject", "s3:GetObject", "s3:PutObject"]
        resources  = ["${local.s3_arn}${local.zero_etl_targets[label].folder}*"]
        conditions = []
      } if target.database != null },
      { for sid in ["WriteTables"] : sid => {
        effect  = "Allow"
        actions = ["glue:CreateTable", "glue:DeleteTable", "glue:GetDatabase", "glue:GetResourcePolicy", "glue:GetTable", "glue:GetTables", "glue:GetTableVersion", "glue:GetTableVersions", "glue:UpdateTable"]
        resources = [
          "${local.glue_arn}:catalog",
          "${local.glue_arn}:database/${local.database_names[target.database]}",
          "${local.glue_arn}:table/${local.database_names[target.database]}/*",
        ]
        conditions = []
      } if target.database != null },
      { for sid in ["WriteTableBucket"] : sid => {
        effect = "Allow"
        actions = [
          "s3tables:CreateNamespace", "s3tables:CreateTable", "s3tables:DeleteTable", "s3tables:GetNamespace", "s3tables:GetTable", "s3tables:GetTableBucket", "s3tables:GetTableBucketEncryption", "s3tables:GetTableData",
          "s3tables:GetTableEncryption", "s3tables:GetTableMetadataLocation", "s3tables:ListNamespaces", "s3tables:ListTables", "s3tables:PutTableData", "s3tables:UpdateTableMetadataLocation",
        ]
        resources  = [target.table_bucket.arn, "${target.table_bucket.arn}/table/*"]
        conditions = []
      } if target.database == null },
      { for sid in ["FindTableBuckets"] : sid => {
        effect     = "Allow"
        actions    = ["s3tables:ListTableBuckets"]
        resources  = ["*"]
        conditions = []
      } if target.database == null },
      { for sid in ["UseConnection"] : sid => {
        effect     = "Allow"
        actions    = ["glue:GetConnection", "glue:GetConnections"]
        resources  = ["${local.glue_arn}:catalog", "${local.glue_arn}:connection/${aws_glue_connection.this[target.network_connection].name}"]
        conditions = []
      } if target.network_connection != null },
      { for sid in ["UseKeys"] : sid => {
        effect     = "Allow"
        actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey"]
        resources  = local.zero_etl_targets[label].keys
        conditions = []
      } if var.encryption == "customer_key" || length(target.kms_key_arns) > 0 },
      local.network_statements["zero-etl/${label}"],
    )
  }

  zero_etl_source_secrets = [for name in local.zero_etl_connections : var.connections[name].secret.arn if contains(keys(var.connections), name) && try(var.connections[name].secret, null) != null]

  zero_etl_source_statements = merge(
    {
      ReadConnections = {
        effect     = "Allow"
        actions    = ["glue:GetConnection", "glue:GetConnections"]
        resources  = concat(["${local.glue_arn}:catalog"], values(local.zero_etl_connection_arns))
        conditions = []
      }
      ReadEntities = {
        effect     = "Allow"
        actions    = ["glue:ListEntities", "glue:RefreshOAuth2Tokens"]
        resources  = ["*"]
        conditions = []
      }
      WriteLogs = {
        effect     = "Allow"
        actions    = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        resources  = [local.zero_etl_log_arn]
        conditions = []
      }
    },
    { for sid in ["ReadSecrets"] : sid => {
      effect     = "Allow"
      actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
      resources  = local.zero_etl_source_secrets
      conditions = []
    } if length(local.zero_etl_source_secrets) > 0 },
  )
}

module "zero_etl_roles" {
  source   = "../../security/iam/role"
  for_each = local.own_zero_etl_roles

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-glue-copy-${each.key}-${terraform_data.region.output}"
  description              = "Lets the zero-ETL integrations of ${local.rendered_name} write to ${each.key}."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = each.value.permissions_boundary_arn
  inline_policies          = { write-copy = { statements = local.zero_etl_statements[each.key] } }
}

module "zero_etl_source_role" {
  source = "../../security/iam/role"
  count  = length(local.zero_etl_connections) > 0 && var.zero_etl_source_role.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-glue-source-${terraform_data.region.output}"
  description              = "Lets the zero-ETL integrations of ${local.rendered_name} read through their connections."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = var.zero_etl_source_role.managed_policy_arns
  permissions_boundary_arn = var.zero_etl_source_role.permissions_boundary_arn
  inline_policies          = { read-source = { statements = local.zero_etl_source_statements } }
}

resource "aws_cloudcontrolapi_resource" "zero_etl_target" {
  for_each = var.zero_etl

  type_name = "AWS::Glue::IntegrationResourceProperty"

  desired_state = jsonencode({
    ResourceArn = local.zero_etl_targets[each.key].arn
    TargetProcessingProperties = merge(
      { RoleArn = local.zero_etl_role_arns[each.key] },
      { for key in ["KmsArn"] : key => var.kms_key_arn if var.encryption == "customer_key" },
      { for key in ["ConnectionName"] : key => aws_glue_connection.this[each.value.network_connection].name if each.value.network_connection != null },
    )
    Tags = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
  })

  depends_on = [module.zero_etl_roles]

  lifecycle {
    precondition {
      condition     = local.partition == "aws"
      error_message = "zero_etl does not work in the partition ${local.partition}: the types of AWS for Cloud Control take only ARNs that start with arn:aws:."
    }
  }
}

resource "aws_cloudcontrolapi_resource" "zero_etl_source" {
  for_each = local.zero_etl_connections

  type_name = "AWS::Glue::IntegrationResourceProperty"

  desired_state = jsonencode({
    ResourceArn                = local.zero_etl_connection_arns[each.key]
    SourceProcessingProperties = { RoleArn = var.zero_etl_source_role.role == null ? module.zero_etl_source_role[0].arn : var.zero_etl_source_role.role.arn }
    Tags                       = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
  })

  depends_on = [module.zero_etl_source_role]
}

resource "aws_cloudcontrolapi_resource" "zero_etl" {
  for_each = local.zero_etl_sources

  type_name = "AWS::Glue::Integration"

  desired_state = jsonencode(merge(
    {
      IntegrationName = each.value.name
      SourceArn       = each.value.connection == null ? each.value.dynamodb_table.arn : local.zero_etl_connection_arns[each.value.connection]
      TargetArn       = local.zero_etl_targets[each.value.target].arn
      Description     = coalesce(each.value.description, "Copies ${each.key} for ${local.rendered_name}")
      Tags            = [for key, value in merge(local.tags, { Name = each.value.name }) : { Key = key, Value = value }]
    },
    { for key in ["KmsKeyId"] : key => var.kms_key_arn if var.encryption == "customer_key" },
    { for key, filter in { DataFilter = each.value.data_filter } : key => filter if filter != null },
    { for key, config in { IntegrationConfig = merge(
      { for name, minutes in { RefreshInterval = each.value.every_minutes } : name => tostring(minutes) if minutes != null },
      { for name in ["ContinuousSync"] : name => false if each.value.once },
    ) } : key => config if length(config) > 0 },
  ))

  depends_on = [aws_cloudcontrolapi_resource.zero_etl_source, aws_cloudcontrolapi_resource.zero_etl_target, data.aws_kms_key.this]
}
