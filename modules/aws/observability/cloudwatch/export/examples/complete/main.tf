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

  application = "shop"
  environment = "prod"
  name        = "export"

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

    log-delivery-to-bucket = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:delivery-source:*"] },
      ]
    }

    log-delivery-to-firehose = {
      principals = { AWS = ["*"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "kms:CallerAccount", values = ["111122223333"] },
        { test = "ArnEquals", variable = "aws:PrincipalArn", values = ["arn:aws:iam::111122223333:role/aws-service-role/delivery.logs.amazonaws.com/AWSServiceRoleForLogDelivery"] },
        { test = "StringEquals", variable = "kms:ViaService", values = ["firehose.us-east-1.amazonaws.com"] },
      ]
    }

    alarms-to-topic = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"] },
      ]
    }

    topic = {
      principals = { Service = ["sns.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"] },
      ]
    }
  }
}

module "bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "export"
  kms_key_arn = module.kms.arn

  logging = {
    create = true
    s3     = { target_bucket = "shop-prod-access-logs-0a1b2c3d" }
  }

  policy_statements = {
    AllowLogDelivery = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/cdn/*"]
      principals        = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:delivery-source:*"] },
      ]
    }
  }

  lifecycle_configuration = {
    rules = {
      delete-old-data = {
        expiration = { days = 365 }
      }
    }
  }
}

module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "cdn"
  log_group_name    = "/aws/vendedlogs/shop/prod/cdn"
  retention_in_days = 30
  kms_key_arn       = module.kms.arn

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:logs:us-east-1:111122223333:*"]
    }
  }
}

module "firehose" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"
  for_each = {
    logs         = { LogDeliveryEnabled = "true" }
    tool-metrics = {}
    all-metrics  = {}
  }

  application = "shop"
  environment = "prod"
  name        = each.key
  kms_key_arn = module.kms.arn
  tags        = each.value

  destination = {
    extended_s3 = {
      s3 = {
        bucket_arn          = module.bucket.arn
        prefix              = "firehose/${each.key}/"
        error_output_prefix = "firehose-errors/${each.key}/"
      }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }
}

resource "aws_xray_resource_policy" "traces" {
  policy_name = "shop-prod-traces"
  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AWSLogDeliveryWrite"
      Effect    = "Allow"
      Principal = { Service = "delivery.logs.amazonaws.com" }
      Action    = "xray:PutTraceSegments"
      Resource  = "*"
      Condition = {
        StringEquals           = { "aws:SourceAccount" = "111122223333" }
        "ForAllValues:ArnLike" = { "logs:LogGeneratingResourceArns" = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678" }
        ArnLike                = { "aws:SourceArn" = "arn:aws:logs:us-east-1:111122223333:delivery-source:*" }
      }
    }]
  })
}

module "export" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website"
  tags        = { Team = "web" }

  log_sources = {
    cdn = {
      resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7"
      log_type     = "ACCESS_LOGS"
    }
    kb-traces = {
      resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"
      log_type     = "TRACES"
    }
  }

  log_destinations = {
    search  = { arn = module.log_group.arn, output_format = "json" }
    archive = { arn = "${module.bucket.arn}/cdn", output_format = "parquet" }
    stream  = { arn = module.firehose["logs"].arn, output_format = "w3c" }
    traces  = { xray = true }
  }

  log_deliveries = {
    cdn-search = {
      source        = "cdn"
      destination   = "search"
      record_fields = ["date", "time", "c-ip", "cs-method", "cs-uri-stem", "sc-status"]
    }
    cdn-archive = {
      source      = "cdn"
      destination = "archive"
      s3          = { suffix_path = "{DistributionId}/{yyyy}/{MM}/{dd}", hive_compatible_path = true }
    }
    cdn-stream = {
      source          = "cdn"
      destination     = "stream"
      field_delimiter = "\t"
    }
    kb-traces = { source = "kb-traces", destination = "traces" }
  }

  metric_streams = {
    tool = {
      firehose_arn             = module.firehose["tool-metrics"].arn
      firehose_kms_key_arn     = module.kms.arn
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-prod-metrics-extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
      output_format            = "opentelemetry1.0"

      include = {
        "AWS/SQS"            = []
        "AWS/ApplicationELB" = ["RequestCount", "TargetResponseTime", "HTTPCode_Target_5XX_Count"]
      }

      additional_statistics = [
        {
          namespace    = "AWS/ApplicationELB"
          metric_names = ["TargetResponseTime"]
          statistics   = ["p50", "p99"]
        },
      ]
    }

    archive = {
      firehose_arn            = module.firehose["all-metrics"].arn
      firehose_kms_key_arn    = module.kms.arn
      output_format           = "json"
      exclude                 = { "AWS/EC2" = ["NetworkPacketsIn", "NetworkPacketsOut"], "AWS/Usage" = [] }
      include_linked_accounts = true
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = []
    thresholds    = { archive_publish_errors = 0.01 }
  }

  depends_on = [module.bucket, module.log_group, aws_xray_resource_policy.traces]
}

output "log_delivery_ids" {
  description = "ID of each log delivery."
  value       = module.export.log_delivery_ids
}

output "metric_stream_arns" {
  description = "ARN of each metric stream."
  value       = module.export.metric_stream_arns
}

output "alarm_arns" {
  description = "Alarm of each metric stream."
  value       = module.export.alarm_arns
}
