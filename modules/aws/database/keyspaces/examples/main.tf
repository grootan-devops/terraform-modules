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
  region = local.region
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-database-alerts"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-tables"

  service_principals = {
    for service in ["cloudwatch", "events", "sns"] : service => {
      service            = "${service}.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  tags        = { Team = "orders" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  types = {
    address = { street = "text", city = "text", zip = "text", country = "text" }
    contact = { name = "text", phones = "list<text>", places = "map<text, frozen<address>>" }
  }

  tables = {
    orders = {
      columns = {
        customer_id   = "uuid"
        ordered_at    = "timestamp"
        order_id      = "timeuuid"
        customer_name = "text"
        status        = "text"
        items         = "map<text, int>"
        ship_to       = "frozen<address>"
        bill_to       = "contact"
      }

      partition_key = ["customer_id"]

      clustering_key = [
        { name = "ordered_at", order = "DESC" },
        { name = "order_id" },
      ]

      static_columns         = ["customer_name"]
      client_side_timestamps = true
      point_in_time_recovery = true
    }

    stock = {
      columns       = { warehouse = "text", product_id = "uuid", amount = "int" }
      partition_key = ["warehouse", "product_id"]

      capacity = {
        write = { min = 10, max = 200, target_percent = 60, wait_after_removing_seconds = 300 }

        read = {
          min            = 50
          max            = 1000
          target_percent = 70

          schedules = {
            morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 300, max = 1000 }
            evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 50, max = 200 }
            sale    = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 800, max = 1000, start = "2027-11-20T00:00:00Z", end = "2027-11-30T00:00:00Z" }
          }
        }
      }
    }

    carts = {
      columns                = { cart_id = "uuid", products = "list<uuid>" }
      partition_key          = ["cart_id"]
      ttl                    = { default_seconds = 604800 }
      point_in_time_recovery = true
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["carts_user_errors"]

    thresholds = {
      system_errors     = 10
      orders_read_units = 2000
    }
  }

  alerts = {
    deleted = {
      sns_topic_arn = module.alerts.arn
      events        = ["keyspace_deleted", "table_deleted"]
      enabled       = true
    }

    changed = {
      sns_topic_arn = module.alerts.arn
      events        = ["keyspace_changed", "table_changed"]
    }
  }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application     = "shop"
  environment     = "prod"
  name            = "reports"
  create_keyspace = false
  keyspace_name   = module.orders.id
  kms_key_arn     = module.kms.arn

  tables = {
    sales_per_day = {
      columns        = { shop = "text", day = "date", total = "decimal" }
      partition_key  = ["shop"]
      clustering_key = [{ name = "day", order = "DESC" }]
    }
  }
}

module "sessions" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/keyspaces?ref=<version>"

  application     = "shop"
  environment     = "prod"
  name            = "sessions"
  keyspace_name   = "shop_sessions"
  encryption      = "aws_key"
  replica_regions = ["eu-west-1"]

  tables = {
    sessions = {
      columns       = { session_id = "uuid", customer_id = "uuid" }
      partition_key = ["session_id"]
      ttl           = { default_seconds = 86400 }
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-app"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    write-orders   = { json = module.orders.writer_policy_json }
    read-reports   = { json = module.reports.reader_policy_json }
    write-sessions = { json = module.sessions.writer_policy_json }

    find-vpc-endpoints = {
      statements = {
        FindVpcEndpoints = {
          actions   = ["ec2:DescribeNetworkInterfaces", "ec2:DescribeVpcEndpoints"]
          resources = ["*"]
        }
      }
    }
  }
}

module "partner_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "partner-reads-reports"

  trusted_principals = {
    partner = { arns = ["arn:aws:iam::${local.partner_account}:role/reporting"] }
  }

  inline_policies = {
    read-reports = { json = module.reports.reader_policy_json }
  }
}
