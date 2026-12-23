terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account-logs"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }

    system-tables = {
      principals = { Service = ["systemtables.cloudwatch.amazonaws.com"] }
      actions    = ["kms:DescribeKey", "kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
      ]
    }

    table-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:us-east-1:111122223333:bucket/aws-cloudwatch/*"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "log-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "archive_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "log-archive"
  kms_key_arn = module.kms.arn

  logging = {
    create = true
    s3     = { target_bucket = "platform-prod-access-logs-0a1b2c3d" }
  }

  lifecycle_configuration = {
    rules = {
      delete-old-logs = {
        expiration = { days = 365 }
      }
    }
  }
}

module "archive_stream" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "log-archive"
  kms_key_arn = module.kms.arn

  destination = {
    extended_s3 = {
      s3 = { bucket_arn = module.archive_bucket.arn }
    }
  }
}

module "archive_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "platform"
  environment      = "prod"
  name             = "logs-to-firehose"
  trusted_services = ["logs.amazonaws.com"]

  trust_conditions = {
    "logs.amazonaws.com" = { source_arns = ["arn:aws:logs:us-east-1:111122223333:*"] }
  }

  inline_policies = {
    firehose = { json = module.archive_stream.producer_policy_json }
  }
}

module "account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/account-settings?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "cloudwatch"
  tags        = { Team = "platform" }

  log_storage_tier = "INTELLIGENT_TIERING"

  log_policies = {
    mask-emails = {
      type = "DATA_PROTECTION_POLICY"
      document = jsonencode({
        Name    = "mask-emails"
        Version = "2021-06-01"
        Statement = [
          {
            Sid            = "Audit"
            DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
            Operation      = { Audit = { FindingsDestination = {} } }
          },
          {
            Sid            = "Mask"
            DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
            Operation      = { Deidentify = { MaskConfig = {} } }
          },
        ]
      })
    }

    archive = {
      type               = "SUBSCRIPTION_FILTER_POLICY"
      selection_criteria = "LogGroupName NOT IN [\"${module.archive_stream.log_group_name}\"]"
      document = jsonencode({
        DestinationArn = module.archive_stream.arn
        RoleArn        = module.archive_role.arn
        FilterPattern  = ""
        Distribution   = "Random"
      })
    }

    lambda-index = {
      type               = "FIELD_INDEX_POLICY"
      selection_criteria = "LogGroupNamePrefix=\"/aws/lambda/\""
      document           = jsonencode({ Fields = ["requestId"], FieldsV2 = { level = { type = "FACET" } } })
    }

    vpc-index = {
      type               = "FIELD_INDEX_POLICY"
      selection_criteria = "DataSourceName = \"amazon_vpc\" AND DataSourceType = \"flow\""
      document           = jsonencode({ Fields = ["srcAddr", "dstAddr"] })
    }

    orders-json = {
      type               = "TRANSFORMER_POLICY"
      selection_criteria = "LogGroupNamePrefix=\"/orders/\""
      document           = jsonencode([{ parseJSON = {} }, { deleteKeys = { withKeys = ["debug"] } }])
    }

    no-metrics-from-tests = {
      type               = "METRIC_EXTRACTION_POLICY"
      selection_criteria = "LogGroupNamePrefix IN [\"/tests/\"]"
      document           = jsonencode({ EmbeddedMetricFormat = { Status = "Disabled" } })
    }
  }

  telemetry_enrichment = true

  otel_enrichment = {
    create  = true
    include = { "AWS/RDS" = ["CPUUtilization", "DatabaseConnections"], "AWS/EC2" = [] }
    exclude = { "AWS/EC2" = ["NetworkPacketsIn", "NetworkPacketsOut"] }
  }

  resource_metrics = {
    sessions = {
      resource_arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:sessions"
      metrics      = ["valkey.memory.used", "valkey.commands.processed"]
    }
  }

  pipelines = {
    vpc-flow-ocsf = {
      data_source = { name = "amazon_vpc", type = "flow" }
      processors = jsonencode([
        { ocsf = { version = "1.5", mapping_version = "1.5.0", schema = { vpc_flow = null } } },
      ])

      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/platform-prod-logs-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-prod-boundary"
    }

    payment-metrics = {
      body = yamlencode({
        pipeline = {
          source = {
            cloudwatch_metrics = {
              format = "otlp"
              selection_criteria = [
                { match_all = ["resource.attributes[\"service.name\"] == \"payment-service\""] },
              ]
            }
          }
          processor = [
            { add_attributes = { attributes = [{ key = "resource.attributes[\"team\"]", value = "payments" }] } },
          ]
          sink = [{ cloudwatch_metrics = {} }]
        }
      })
    }
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  s3_tables = {
    create  = true
    sources = [{ name = "amazon_vpc", type = "flow" }]

    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/platform-prod-logs-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-prod-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["payment-metrics_warnings"]
    thresholds    = { transformation_errors = 100 }
  }

  depends_on = [module.archive_role]
}

output "s3_table_bucket_arn" {
  description = "Table bucket with the logs, for Athena."
  value       = module.account_settings.s3_table_bucket_arn
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.account_settings.alarm_arns
}

output "log_archive_bucket" {
  description = "Bucket that receives a copy of all logs."
  value       = module.archive_bucket.name
}
