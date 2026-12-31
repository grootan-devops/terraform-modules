data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
  warehouse  = var.connect_warehouse ? var.warehouse : null
  alarms     = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  own_tags   = { Application = [var.application], Environment = [var.environment] }

  # The script of the check comes with the first release of the code.
  canary = var.alarms && var.code_released

  load_balancer = { LoadBalancer = var.load_balancer.arn_suffix }
  alarm_names   = { for label, arn in var.load_balancer.alarm_arns : label => element(split(":", arn), 6) }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "monitoring"
  deletion_window_in_days = var.protect ? 30 : 7

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/internet-monitor/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/fis/${local.base_name}-*",
        ]
      }]
    }
  }
}

module "outage" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"
  count  = var.alarms ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = "shop"
  sns_topic_arn = var.alarm_topic_arn

  alarms = {
    no_orders = {
      description         = "Nobody ordered for hours. Open the shop, buy something, and look at the payment company."
      namespace           = "Shop"
      metric_name         = "OrdersPlaced"
      dimensions          = { Environment = var.environment }
      statistic           = "Sum"
      period              = 3600
      evaluation_periods  = var.hours_without_orders
      comparison_operator = "LessThanThreshold"
      threshold           = 1
      treat_missing_data  = "breaching"
    }
  }

  composite_alarms = {
    down = {
      description  = "Customers see errors, or no pod answers. Call the person on duty."
      rule         = "ALARM(errors) OR ALARM(no_pods)"
      other_alarms = { errors = local.alarm_names["target_errors"], no_pods = local.alarm_names["shop_unhealthy_targets"] }
    }
  }
}

module "dashboard" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/dashboard?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"

  dashboards = {
    overview = {
      widgets = concat(
        [
          { text = "# The shop in ${var.environment}\n${var.site_url}", width = 24, height = 2 },
        ],
        !var.alarms ? [] : [
          { title = "Alarms", width = 24, height = 3, alarm_arns = concat(values(module.outage[0].alarm_arns), values(var.load_balancer.alarm_arns), values(var.cluster.alarm_arns)) },
        ],
        [
          {
            title = "Requests and errors"
            stat  = "Sum"
            metrics = [
              { namespace = "AWS/ApplicationELB", name = "RequestCount", dimensions = local.load_balancer, label = "Requests" },
              { namespace = "AWS/ApplicationELB", name = "HTTPCode_Target_5XX_Count", dimensions = local.load_balancer, label = "Errors", axis = "right" },
            ]
          },
          {
            title = "How long customers wait"
            metrics = [
              { namespace = "AWS/ApplicationELB", name = "TargetResponseTime", dimensions = local.load_balancer, stat = "p50", label = "Half of the requests" },
              { namespace = "AWS/ApplicationELB", name = "TargetResponseTime", dimensions = local.load_balancer, stat = "p99", label = "99 percent" },
            ]
          },
          {
            title   = "Errors of the functions"
            stat    = "Sum"
            metrics = [for name in values(var.function_names) : { namespace = "AWS/Lambda", name = "Errors", dimensions = { FunctionName = name }, label = name }]
          },
          {
            title   = "Database, in ACU"
            metrics = [{ namespace = "AWS/RDS", name = "ServerlessDatabaseCapacity", dimensions = { DBClusterIdentifier = var.database.id }, stat = "Maximum", label = "Largest instance" }]
          },
        ],
      )
    }
  }
}

module "canary_results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  count  = local.canary ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = "website-checks"
  kms_key_arn   = module.key.arn
  force_destroy = true
  retention     = { delete_after_days = 30 }
}

module "website" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/website-monitoring?ref=<version>"
  count  = local.canary ? 1 : 0

  application     = var.application
  environment     = var.environment
  name            = "shop"
  artifact_bucket = module.canary_results[0].name
  kms_key_arn     = module.key.arn

  canaries = {
    home = {
      s3_bucket             = var.files_bucket.name
      s3_key                = "code/canaries/home.zip"
      handler               = "home.handler"
      schedule              = "rate(15 minutes)"
      environment_variables = { SHOP_URL = var.site_url }
    }
  }

  alarms = local.alarms
}

module "network" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitoring?ref=<version>"
  count  = var.alarms ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "shop"

  # Tells if a provider somewhere on the internet has a problem, and which customers feel it.
  internet_monitors     = { site = { resource_arns = [var.site_arn], max_city_networks = 100 } }
  internet_monitor_logs = { retention_in_days = var.log_retention_in_days }
  kms_key_arn           = module.key.arn

  # Asks the DNS server of the warehouse over the VPN, all the time.
  probe_monitors = local.warehouse == null ? {} : {
    warehouse = {
      probes = {
        for index, subnet in slice(var.subnet_ids["app"], 0, 2) : "zone-${index + 1}" => {
          source_subnet_arn = "arn:${local.partition}:ec2:${local.region}:${local.account_id}:subnet/${subnet}"
          destination       = local.warehouse.dns_servers[0]
          tcp_port          = 53
        }
      }
    }
  }

  alarms = local.alarms
}

module "resilience" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/resilience-hub?ref=<version>"
  count  = var.check_resilience ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "shop"
  kms_key_arn = module.key.arn

  policies = {
    shop = {
      description             = "Customers notice at once when the shop is down."
      availability_target     = 99.9
      minutes_between_backups = 1440
      multi_az                = { approach = "ACTIVE_ACTIVE", rpo_minutes = 5, rto_minutes = 15 }
    }
  }
  systems = { shop = { description = "The online shop", user_journeys = { buy = { description = "From the product to the paid order", policy = "shop" } } } }
  services = {
    shop = {
      description = "Everything of the shop in this Region"
      regions     = [local.region]
      policy      = "shop"
      systems     = { shop = ["buy"] }
      sources = {
        tags    = { tags = local.own_tags }
        cluster = { eks = { cluster_arn = var.cluster.arn, namespaces = ["shop"] } }
      }
    }
  }

  # Only a person starts it: one zone loses its power for 30 minutes. It stops by itself when customers feel it.
  failure_tests = {
    lose-a-zone = {
      description     = "One zone loses its power for 30 minutes"
      stop_alarm_arns = [module.outage[0].alarm_arns["down"]]
      ready_made      = { type = "ZONE_OUTAGE", zone = var.zones[1], minutes = 30, tags = { for name, values in local.own_tags : name => values[0] } }
    }
  }
  failure_test_logs = { create = true, retention_in_days = var.log_retention_in_days }

  alerts = { results = { sns_topic_arn = var.alarm_topic_arn } }
}

module "aws_news" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "aws-news"

  rules = {
    health = {
      description = "AWS plans maintenance, or has a problem that touches this account."
      enabled     = var.alarms
      pattern     = jsonencode({ source = ["aws.health"], detail-type = ["AWS Health Event"] })
      targets     = { team = { type = "sns", arn = var.alarm_topic_arn } }
    }
  }
}

module "groups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "shop"
  groups      = { all = { description = "Everything of the shop in ${var.environment}", match_tags = local.own_tags } }
}
