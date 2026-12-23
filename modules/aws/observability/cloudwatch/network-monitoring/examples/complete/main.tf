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
  name        = "network"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/internet-monitor/orders-prod-net-*"] },
      ]
    }
  }

  service_principals = {
    log_delivery = {
      service         = "delivery.logs.amazonaws.com"
      actions         = ["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey", "kms:DescribeKey"]
      source_accounts = ["111122223333"]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
    health_events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:orders-prod-network-alerts" }
    }
  }
}

module "measurements" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "measurements"
  kms_key_arn = module.kms.arn

  policy_statements = {
    LogDeliveryAclCheck = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
    LogDeliveryWrite = {
      actions    = ["s3:PutObject"]
      principals = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
      ]
    }
  }

  lifecycle_configuration = {
    rules = {
      expire = {
        expiration                    = { days = 90 }
        noncurrent_version_expiration = { noncurrent_days = 7 }
      }
    }
  }

  logging = {
    create = true
    s3     = { target_bucket = "orders-prod-access-logs" }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "network-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }

  policy_statements = {
    HealthEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "network" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "net"

  tags = {
    Team = "network"
  }

  internet_monitors = {
    web = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0",
        "arn:aws:cloudfront::111122223333:distribution/E1ABCDEFGHIJKL",
      ]
      traffic_percentage      = 100
      max_city_networks       = 500
      health_event_thresholds = { availability = 98, performance = 95 }
      s3_delivery             = { bucket_name = module.measurements.name, prefix = "web", enabled = true }
    }
    desktops = {
      resource_arns = ["arn:aws:workspaces:us-east-1:111122223333:directory/d-0123456789"]
      enabled       = false
    }
  }

  internet_monitor_logs = { retention_in_days = 30 }
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn

  probe_monitors = {
    datacenter = {
      aggregation_period = 30
      probes = {
        ping-a = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
          destination       = "192.168.10.1"
        }
        ping-b = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef1"
          destination       = "192.168.10.1"
        }
        database-a = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
          destination       = "192.168.20.15"
          tcp_port          = 5432
          packet_size       = 1400
        }
      }
    }
    datacenter-ipv6 = {
      probes = {
        ping = {
          source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
          destination       = "2001:db8::10"
        }
      }
    }
  }

  flow_scope = {
    targets = [
      { account_id = "111122223333" },
      { account_id = "444455556666", region = "us-east-1" },
    ]
  }

  flow_monitors = {
    between-zones = {
      local  = ["us-east-1a"]
      remote = ["us-east-1b", "us-east-1c"]
    }
    storage = {
      local  = ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0", "arn:aws:eks:us-east-1:111122223333:cluster/orders-prod"]
      remote = ["S3", "DynamoDB"]
    }
    to-europe = {
      local  = ["us-east-1"]
      remote = ["eu-west-1"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["desktops_availability", "desktops_performance"]

    thresholds = {
      datacenter_packet_loss = 2
      datacenter_round_trip  = 20000
      storage_timeouts       = 100
      web_bytes_out          = 500000000000
      web_bytes_in           = 100000000000
      web_traffic_monitored  = 80
    }
  }
}

module "network_payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"

  application = "payments"
  environment = "prod"
  name        = "net"

  flow_scope = { arn = module.network.flow_scope_arn }

  flow_monitors = {
    all = { local = ["arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef2"] }
  }
}

module "health_events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "network"
  create_bus  = false
  kms_key_arn = module.kms.arn

  rules = {
    orders-prod-internet-health = {
      description   = "Internet Monitor health events"
      event_pattern = jsonencode({ source = ["aws.internetmonitor"] })
    }
  }

  targets = {
    alerts = {
      rule_name = "orders-prod-internet-health"
      arn       = module.alerts.arn
    }
  }
}

output "flow_scope_arn" {
  description = "Scope for other calls in this account and Region."
  value       = module.network.flow_scope_arn
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.network.alarm_arns
}

output "probe_ids" {
  description = "Probe IDs, to find their metrics."
  value       = module.network.probe_ids
}
