terraform {
  required_version = ">= 1.9.0"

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

variable "alarm_topic_arn" {
  description = "SNS topic that receives the stream alarms, for example arn:aws:sns:us-east-1:111122223333:orders-prod-alerts."
  type        = string
}

# The stream key. Same-account roles need no key-policy statement: the key policy's account root
# statement lets IAM policies grant key use, and each role below gets the module's policy JSON.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "prod"
  name        = "events"
}

module "producer_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "events-producer"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { kinesis-producer = module.kinesis.producer_policy_json }
}

module "reader_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "events-reader"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies  = { kinesis-reader = module.kinesis.consumer_policy_json }
}

module "analytics_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "orders"
  environment      = "prod"
  name             = "events-analytics"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { kinesis-analytics = module.kinesis.consumer_efo_policy_json["analytics"] }
}

module "kinesis" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn

  tags = {
    DataClassification = "internal"
  }

  capacity = {
    mode        = "provisioned"
    shard_count = 4
  }

  stream = {
    max_record_size_in_kib    = 2048
    shard_level_metrics       = ["IncomingBytes", "OutgoingBytes", "IteratorAgeMilliseconds"]
    enforce_consumer_deletion = false
  }

  producer_role_arns = {
    api = module.producer_role.arn
  }

  consumer_role_arns = {
    reader = module.reader_role.arn
  }

  consumers = {
    analytics = {
      role_arns = { analytics = module.analytics_role.arn }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    disabled      = ["put_record_success"]
    thresholds = {
      iterator_age                   = 3600000
      analytics_millis_behind_latest = 600000
    }
  }
}

output "stream_arn" {
  description = "ARN of the stream, for a Lambda event source mapping or a Firehose source."
  value       = module.kinesis.arn
}

output "consumer_arns" {
  description = "Map of consumers key to enhanced fan-out consumer ARN."
  value       = module.kinesis.consumer_arns
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN."
  value       = module.kinesis.alarm_arns
}
