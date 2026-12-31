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

  application = "orders"
  environment = "prod"
  name        = "logs"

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

    anomaly-detector = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
      ]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws-crypto-ec:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:anomaly-detector:*"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:anomaly-detector:*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-log-alerts" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "log-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "archive_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "log-archive"
  kms_key_arn = module.kms.arn

  lifecycle_rules = {
    keep-one-year = { move_after_days = { GLACIER_IR = 90 }, delete_after_days = 365 }
  }
}

module "archive" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "log-archive"
  kms_key_arn = module.kms.arn

  bucket      = { arn = module.archive_bucket.arn }
  destination = { s3 = { path = "api/", compression = "UNCOMPRESSED" } }
}

module "live" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "live-logs"
  kms_key_arn = module.kms.arn
}

module "send_logs_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "send-logs"
  description      = "CloudWatch Logs sends the API logs to Firehose and Kinesis."
  trusted_services = ["logs.amazonaws.com"]
  trust_conditions = { "logs.amazonaws.com" = { source_arns = ["arn:aws:logs:us-east-1:111122223333:*"] } }

  inline_policies = {
    firehose = { json = module.archive.producer_policy_json }
    kinesis  = { json = module.live.producer_policy_json }
  }
}

module "masking_audit" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "api-masking-audit"
  log_group_name    = "/aws/vendedlogs/orders/prod/api-masking-audit"
  kms_key_arn       = module.kms.arn
  retention_in_days = 365

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:logs:us-east-1:111122223333:*"]
    }
  }
}

module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "api"
  tags              = { Team = "payments" }
  log_group_name    = "/orders/prod/api"
  encryption        = "customer_key"
  kms_key_arn       = module.kms.arn
  retention_in_days = 90
  log_group_class   = "STANDARD"
  log_streams       = ["app", "audit"]

  protection = {
    deletion_protection_enabled = true
    skip_destroy                = false
  }

  transformer = [
    { parse_json = {} },
    { rename_keys = [{ key = "lvl", rename_to = "level" }] },
    { upper_case_string = ["level"] },
    { add_keys = [{ key = "service", value = "orders-api" }] },
    { type_converter = [{ key = "duration", type = "integer" }] },
    { delete_keys = ["debug"] },
  ]

  metric_filters = {
    errors = {
      pattern                   = "{ $.level = \"ERROR\" }"
      metric_name               = "ErrorCount"
      metric_namespace          = "Orders/Api"
      metric_value              = "1"
      default_value             = 0
      unit                      = "Count"
      apply_on_transformed_logs = true
    }

    duration = {
      pattern                   = "{ $.duration = * }"
      metric_name               = "Duration"
      metric_namespace          = "Orders/Api"
      metric_value              = "$.duration"
      dimensions                = { Route = "$.route" }
      unit                      = "Milliseconds"
      apply_on_transformed_logs = true
    }
  }

  subscription_filters = {
    archive = {
      destination_arn = module.archive.arn
      role_arn        = module.send_logs_role.arn
    }

    # function = true lets CloudWatch Logs call the function.
    error_notes = {
      destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-error-notes:live"
      function        = true
      filter_pattern  = "{ $.level = \"FATAL\" }"
    }

    live_errors = {
      destination_arn           = module.live.arn
      role_arn                  = module.send_logs_role.arn
      filter_pattern            = "{ $.level = \"ERROR\" }"
      distribution              = "Random"
      emit_system_fields        = ["@aws.account", "@aws.region"]
      apply_on_transformed_logs = true
    }
  }

  data_protection = {
    create             = true
    description        = "Mask customer data."
    data_identifiers   = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress", "order_id"]
    audit_destinations = { cloudwatch_logs_log_group = module.masking_audit.name }

    custom_data_identifiers = {
      order_id = "ORD-[0-9]{8}"
    }
  }

  index_policy = {
    create = true
    fields = { requestId = {}, level = { type = "FACET" } }
  }

  anomaly_detector = {
    create               = true
    enabled              = true
    visibility_days      = 21
    evaluation_frequency = "FIFTEEN_MIN"
    filter_pattern       = "{ $.level = \"ERROR\" }"
  }

  saved_queries = {
    errors  = "fields @timestamp, @message | filter level = 'ERROR' | sort @timestamp desc | limit 50"
    slowest = "fields @timestamp, duration | sort duration desc | limit 20"
  }

  scheduled_queries = {
    errors_of_the_week = {
      description         = "Errors by route, for the meeting on Monday."
      query               = "filter level = 'ERROR' | stats count(*) as errors by route | sort errors desc"
      language            = "CWLI"
      schedule            = "cron(0 7 ? * MON *)"
      timezone            = "Europe/Berlin"
      window_minutes      = 10080
      enabled             = true
      more_log_group_arns = [module.debug_logs.arn]
      more_kms_key_arns   = ["arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f"]
      s3                  = { bucket_arn = module.archive_bucket.arn, path = "reports/errors/", kms_key_arn = module.kms.arn }
    }
  }

  scheduled_query_roles = {
    query_policy_arns        = ["arn:aws:iam::111122223333:policy/orders-prod-unmask-logs"]
    delivery_policy_arns     = ["arn:aws:iam::111122223333:policy/orders-prod-more-rights"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["live_errors_delivery_throttling"]

    thresholds = {
      errors_count            = 10
      incoming_bytes          = 5000000000
      incoming_events         = 1
      archive_delivery_errors = 100
      archive_forwarded_bytes = 1000000000
      emf_parsing_errors      = 1
      emf_validation_errors   = 1
    }
  }
}

module "flow_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "prod"
  name           = "flow-logs"
  log_group_name = "/aws/vendedlogs/orders/prod/flow-logs"
  kms_key_arn    = module.kms.arn
  transformer    = [{ parse_aws = "vpc" }]

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = ["111122223333"]
    }
  }

  subscription_filters = {
    security_account = {
      destination_arn = "arn:aws:logs:us-east-1:444455556666:destination:flow-logs"
    }
  }
}

module "debug_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "orders"
  environment       = "prod"
  name              = "debug"
  log_group_name    = "/orders/prod/debug"
  encryption        = "aws_key"
  log_group_class   = "INFREQUENT_ACCESS"
  retention_in_days = 30
  protection        = { skip_destroy = true }
}
