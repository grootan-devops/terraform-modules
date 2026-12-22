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

variable "certificate_arn" {
  description = "ACM certificate in this account and Region, for example the arn output of security/acm."
  type        = string
  default     = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
}

variable "log_bucket" {
  description = "Caller-owned S3 bucket in this Region with SSE-S3 default encryption. Its policy must include module.alb.access_logs_bucket_policy_statement_json."
  type        = string
  default     = "shop-prod-alb-logs"
}

# A public HTTPS load balancer: HTTP redirects to HTTPS, weighted forwarding to two target groups,
# a Cognito-protected admin path, a Lambda-backed path and alarms to an SNS topic.
module "alb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/alb?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  tags        = { Team = "storefront" }

  network = {
    vpc_id          = "vpc-0123456789abcdef0"
    subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1", "subnet-0123456789abcdef2"]
    internet_facing = true
  }

  security_group = {
    ingress = {
      https = { from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0", description = "HTTPS from the internet" }
      http  = { from_port = 80, to_port = 80, cidr_ipv4 = "0.0.0.0/0", description = "HTTP, redirected to HTTPS" }
    }
    egress = {
      targets = { from_port = 8080, to_port = 8080, cidr_ipv4 = "10.0.0.0/16", description = "Targets and health checks" }
    }
  }

  load_balancer = {
    deletion_protection = true
    idle_timeout        = 120
  }

  access_logs = {
    bucket = var.log_bucket
    prefix = "web"
  }

  connection_logs = {
    enabled = true
    bucket  = var.log_bucket
    prefix  = "web-connections"
  }

  target_groups = {
    app = {
      target_type  = "ip"
      protocol     = "HTTP"
      port         = 8080
      health_check = { path = "/healthz" }
    }
    app_canary = {
      target_type  = "ip"
      protocol     = "HTTP"
      port         = 8080
      health_check = { path = "/healthz" }
    }
    reports = {
      target_type = "lambda"
      targets = {
        live = { target_id = "arn:aws:lambda:eu-west-1:111122223333:function:shop-reports:live" }
      }
    }
  }

  listeners = {
    http = {
      port     = 80
      protocol = "HTTP"
      default_action = {
        redirect = { protocol = "HTTPS", port = "443" }
      }
    }
    https = {
      port             = 443
      protocol         = "HTTPS"
      certificate_arn  = var.certificate_arn
      response_headers = { strict_transport_security = "max-age=31536000; includeSubDomains", x_content_type_options = "nosniff" }
      default_action = {
        forward = {
          target_groups = { app = { weight = 90 }, app_canary = { weight = 10 } }
        }
      }
      rules = {
        admin = {
          priority   = 10
          conditions = { path_pattern = { values = ["/admin/*"] } }
          action = {
            authenticate_cognito = {
              user_pool_arn       = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_AbCdEf123"
              user_pool_client_id = "1example23456789"
              user_pool_domain    = "auth.shop.example.com"
            }
            forward = { target_groups = { app = {} } }
          }
        }
        reports = {
          priority   = 20
          conditions = { path_pattern = { values = ["/reports/*"] } }
          action     = { forward = { target_groups = { reports = {} } } }
        }
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-alerts"
    thresholds    = { target_5xx = 50 }
  }
}

output "dns_name" {
  value = module.alb.dns_name
}

output "zone_id" {
  value = module.alb.zone_id
}

output "target_group_arns" {
  value = module.alb.target_group_arns
}

output "access_logs_bucket_policy" {
  value = module.alb.access_logs_bucket_policy_statement_json
}
