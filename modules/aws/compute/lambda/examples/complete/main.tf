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

# In a real stack these come from security/kms (arn), network/vpc (id, subnet_ids),
# integration/sqs (arn), database/dynamodb (stream_arn), integration/dlq (arn) and
# integration/sns (arn). Placeholders are shown.
locals {
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  vpc_id              = "vpc-0123456789abcdef0"
  subnet_ids          = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb", "subnet-0cccccccccccccccc"]
  endpoint_prefix     = "pl-0123456789abcdef0"
  orders_queue_arn    = "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders"
  orders_stream_arn   = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/stream/2026-12-01T00:00:00.000"
  failure_queue_arn   = "arn:aws:sqs:us-east-1:111122223333:shop-prod-worker-failures-dlq"
  alerts_topic_arn    = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
  frontend_role_arn   = "arn:aws:iam::111122223333:role/shop-prod-frontend"
  nightly_rule_arn    = "arn:aws:events:us-east-1:111122223333:rule/shop-prod-nightly"
  boundary_policy_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"
}

module "worker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application              = "shop"
  environment              = "prod"
  name                     = "worker"
  kms_key_arn              = local.kms_key_arn
  permissions_boundary_arn = local.boundary_policy_arn

  tags = {
    Team = "payments"
  }

  package = {
    s3_bucket         = "shop-artifacts"
    s3_key            = "worker/1.4.2.zip"
    s3_object_version = "3HL4kqtJlcpXroDTDmJ.rmSpXd3dIbrHY"
    runtime           = "python3.13"
    handler           = "app.handler"
  }

  function = {
    description                    = "Processes orders from the queue and the table stream"
    architecture                   = "arm64"
    memory_size                    = 512
    timeout                        = 60
    reserved_concurrent_executions = 50
    tracing_mode                   = "Active"
    environment_variables = {
      LOG_LEVEL = "INFO"
    }
  }

  network = {
    vpc_id     = local.vpc_id
    subnet_ids = local.subnet_ids
    egress_rules = {
      https = {
        from_port      = 443
        to_port        = 443
        prefix_list_id = local.endpoint_prefix
        description    = "AWS APIs through VPC endpoints"
      }
    }
  }

  logging = {
    retention_in_days     = 30
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  event_sources = {
    orders = {
      arn                                = local.orders_queue_arn
      batch_size                         = 20
      maximum_batching_window_in_seconds = 5
      maximum_concurrency                = 10
      report_batch_item_failures         = true
    }
    stream = {
      arn                        = local.orders_stream_arn
      batch_size                 = 100
      report_batch_item_failures = true
    }
  }

  failure_destination = {
    arn = local.failure_queue_arn
  }

  alias = {
    name = "live"
  }

  provisioned_concurrency = {
    executions = 5
  }

  function_url = {
    create       = true
    invoker_arns = [local.frontend_role_arn]
  }

  invokers = {
    nightly = {
      principal  = "events.amazonaws.com"
      source_arn = local.nightly_rule_arn
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
    thresholds = {
      errors = 5
    }
  }
}

output "alias_arn" {
  value = module.worker.alias_arn
}

output "role_arn" {
  value = module.worker.role_arn
}

output "function_url" {
  value = module.worker.function_url
}
