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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recovery"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-recovery-alerts" }
    }
  }

}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recovery-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "on_call_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "on-call"

  trusted_principals = {
    on_call = { account_ids = ["111122223333"], require_mfa = true }
  }

  inline_policies = {
    approve-recovery = {
      statements = {
        Approve = {
          actions   = ["arc-region-switch:ApprovePlanExecutionStep"]
          resources = ["arn:aws:arc-region-switch::111122223333:plan/shop-prod-recovery-shop:*"]
        }
      }
    }
  }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "public"
  domain_name = "example.com"
  type        = "public"
}

module "recovery" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/arc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recovery"
  tags        = { Team = "platform" }

  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/recovery-key"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  zonal_autoshift = {
    web = {
      resource_arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef"
      outcome_alarm_arns  = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-prod-web-errors"]
      blocking_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-prod-release-running"]
      allowed_windows     = ["Tue:09:00-Tue:15:00", "Thu:09:00-Thu:15:00"]
      blocked_dates       = ["2027-11-26"]
    }
  }

  region_switch_plans = {
    shop = {
      description           = "Moves the shop between Ireland and Virginia"
      regions               = ["eu-west-1", "us-east-1"]
      primary_region        = "eu-west-1"
      recovery_time_minutes = 30
      quota_checks          = "warn"

      alarms = {
        ireland = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-prod-web-errors" }
        outage  = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-prod-website-down", type = "trigger" }
      }

      triggers = {
        outage = {
          description           = "The website does not answer, seen from Virginia"
          action                = "activate"
          target_region         = "us-east-1"
          conditions            = { outage = "red" }
          minimum_delay_minutes = 120
        }
      }

      report = { bucket_name = "shop-prod-recovery-reports", prefix = "region-switch", kms_key_arn = module.kms.arn }

      workflows = {
        failover = {
          description = "The same steps for both Regions"
          action      = "activate"
          steps = [
            {
              name            = "ask"
              description     = "A person of the on-call team says yes"
              timeout_minutes = 30
              approval        = { role_arn = module.on_call_role.arn }
            },
            {
              name = "prepare"
              parallel = [
                {
                  name = "database"
                  aurora_global = {
                    global_cluster_id  = "shop-prod-orders"
                    failover_unplanned = true
                    cluster_arns = {
                      "eu-west-1" = "arn:aws:rds:eu-west-1:111122223333:cluster:shop-prod-orders"
                      "us-east-1" = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-orders"
                    }
                  }
                },
                {
                  name = "containers"
                  ecs = {
                    wait_for_healthy_targets = true
                    services = [
                      { cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/shop-prod", service_arn = "arn:aws:ecs:eu-west-1:111122223333:service/shop-prod/web" },
                      { cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod", service_arn = "arn:aws:ecs:us-east-1:111122223333:service/shop-prod/web" },
                    ]
                  }
                },
              ]
            },
            {
              name = "smoke-test"
              lambda = {
                skip_unplanned = true
                functions = [
                  { arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-smoke-test" },
                  { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-smoke-test" },
                ]
              }
            },
            {
              name         = "traffic"
              health_check = { zone_id = module.zone.id, record_name = "shop.example.com", record_sets = { "eu-west-1" = "ireland", "us-east-1" = "virginia" } }
            },
          ]
        }
      }
    }
  }

  routing_control_cluster = { create = true, network_type = "IPV4" }

  control_panels = {
    payments = {
      controls = ["ireland", "virginia", "maintenance"]
      safety_rules = {
        one-region-on = { threshold = 1, asserted_controls = ["ireland", "virginia"] }
        maintenance   = { type = "OR", gating_controls = ["maintenance"], target_controls = ["ireland", "virginia"] }
      }
    }
  }

  alerts = {
    zones = { sns_topic_arn = module.alerts.arn, events = ["autoshift", "practice_run_failed", "manual_shift"] }
    plans = { sns_topic_arn = module.alerts.arn, events = ["plan_execution", "plan_warning"] }
  }
}

module "records" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = "shop"
  environment   = "prod"
  name          = "shop"
  domain_name   = "example.com"
  type          = "public"
  existing_zone = { id = module.zone.id }

  health_checks = {
    payments_ireland  = { routing_control = { arn = module.recovery.routing_control_arns["payments/ireland"] } }
    payments_virginia = { routing_control = { arn = module.recovery.routing_control_arns["payments/virginia"] } }
  }

  records = {
    shop_ireland = {
      description     = "Shop in Ireland, moved by the Region switch plan"
      name            = "shop"
      type            = "A"
      ttl             = 60
      values          = ["203.0.113.10"]
      set_identifier  = "ireland"
      routing         = { failover = "PRIMARY" }
      health_check_id = module.recovery.health_check_ids["shop"]["shop.example.com/eu-west-1"]
    }
    shop_virginia = {
      description     = "Shop in Virginia, moved by the Region switch plan"
      name            = "shop"
      type            = "A"
      ttl             = 60
      values          = ["203.0.113.20"]
      set_identifier  = "virginia"
      routing         = { failover = "SECONDARY" }
      health_check_id = module.recovery.health_check_ids["shop"]["shop.example.com/us-east-1"]
    }
    payments_ireland = {
      description  = "Payments in Ireland, on while the routing control is On"
      name         = "payments"
      type         = "A"
      ttl          = 60
      values       = ["203.0.113.30"]
      routing      = { failover = "PRIMARY" }
      health_check = "payments_ireland"
    }
    payments_virginia = {
      description  = "Payments in Virginia, on while the routing control is On"
      name         = "payments"
      type         = "A"
      ttl          = 60
      values       = ["203.0.113.40"]
      routing      = { failover = "SECONDARY" }
      health_check = "payments_virginia"
    }
  }
}
