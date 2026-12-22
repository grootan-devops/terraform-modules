terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed key from security/kms. Its key policy must hold the log group statements and, because the anomaly detector is on, the anomaly detector statements listed in the module README."
  type        = string
}

variable "kinesis_stream_arn" {
  description = "Central Kinesis stream that receives the subscription."
  type        = string
}

variable "kinesis_role_arn" {
  description = "Caller-owned role that logs.amazonaws.com assumes to put records on the stream."
  type        = string
}

variable "log_shipper_function_arn" {
  description = "Lambda function that receives the subscription. The caller adds its aws_lambda_permission for logs.amazonaws.com first."
  type        = string
}

variable "central_logs_destination_arn" {
  description = "Cross-account CloudWatch Logs destination in the central logging account, same Region."
  type        = string
}

variable "delivery_source_arn" {
  description = "ARN of the CloudWatch Logs delivery source that writes vended logs into this log group."
  type        = string
}

data "aws_caller_identity" "current" {}

module "log_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"

  application    = "orders"
  environment    = "prod"
  name           = "api"
  log_group_name = "/aws/lambda/orders-prod-api"
  kms_key_arn    = var.kms_key_arn

  retention_in_days = 90
  log_group_class   = "STANDARD"

  protection = {
    deletion_protection_enabled = true
    skip_destroy                = true
  }

  tags = {
    Team = "payments"
  }

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = [var.delivery_source_arn]
    }
  }

  log_streams = ["audit"]

  metric_filters = {
    errors = {
      pattern          = "{ $.level = \"ERROR\" }"
      metric_name      = "ErrorCount"
      metric_namespace = "Orders/Api"
      metric_value     = "1"
      default_value    = 0
      unit             = "Count"
    }
    latency = {
      pattern          = "{ $.latency_ms = * }"
      metric_name      = "LatencyMs"
      metric_namespace = "Orders/Api"
      metric_value     = "$.latency_ms"
      dimensions       = { Route = "$.route" }
      unit             = "Milliseconds"
    }
  }

  subscription_filters = {
    central = {
      destination_arn = var.central_logs_destination_arn
    }
    kinesis = {
      destination_arn = var.kinesis_stream_arn
      role_arn        = var.kinesis_role_arn
      filter_pattern  = "{ $.level = \"ERROR\" }"
      distribution    = "Random"
    }
    shipper = {
      destination_arn    = var.log_shipper_function_arn
      emit_system_fields = ["@aws.account", "@aws.region"]
    }
  }

  data_protection = {
    create           = true
    description      = "Mask e-mail addresses and order tokens"
    data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress", "order_token"]
    custom_data_identifiers = {
      order_token = "ord_[a-z0-9]{16}"
    }
  }

  index_policy = {
    create = true
    fields = {
      RequestId = {}
      Route     = { type = "FACET" }
    }
  }

  anomaly_detector = {
    create               = true
    visibility_days      = 21
    evaluation_frequency = "FIFTEEN_MIN"
  }
}

output "log_group_arn" {
  value = module.log_group.arn
}

output "metric_filter_names" {
  value = module.log_group.metric_filter_names
}

output "anomaly_detector_arn" {
  value = module.log_group.anomaly_detector_arn
}
