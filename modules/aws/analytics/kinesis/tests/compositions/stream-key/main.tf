terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# security/kms creates the key; its ARN is unknown until apply.
module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "events"
}

# security/iam/role creates the reader role; its ARN is unknown until apply. The role takes the
# stream's identity policy JSON, and the stream takes the role ARN: no cycle, because the policy
# JSON depends only on the stream and the key.
module "reader_role" {
  source = "../../../../../security/iam/role"

  application      = "orders"
  environment      = "dev"
  name             = "events-reader"
  trusted_services = ["lambda.amazonaws.com"]
  inline_policies = {
    kinesis-reader    = module.kinesis.consumer_policy_json
    kinesis-analytics = module.kinesis.consumer_efo_policy_json["analytics"]
  }
}

module "kinesis" {
  source = "../../.."

  application = "orders"
  environment = "dev"
  name        = "events"
  kms_key_arn = module.kms.arn

  consumer_role_arns = {
    reader = module.reader_role.arn
  }

  consumers = {
    analytics = {
      role_arns = { reader = module.reader_role.arn }
    }
  }
}

# A Lambda event source mapping takes the stream arn output (shared throughput) and a consumer
# ARN (enhanced fan-out).
resource "aws_lambda_event_source_mapping" "shared" {
  event_source_arn  = module.kinesis.arn
  function_name     = "orders-dev-reader"
  starting_position = "LATEST"
}

resource "aws_lambda_event_source_mapping" "fan_out" {
  event_source_arn  = module.kinesis.consumer_arns["analytics"]
  function_name     = "orders-dev-reader"
  starting_position = "LATEST"
}
