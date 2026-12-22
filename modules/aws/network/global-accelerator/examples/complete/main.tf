terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The stack's own Region.
provider "aws" {
  region = "eu-west-1"
}

# Global Accelerator's control plane and metrics are in us-west-2. The module receives
# this provider; the SNS topic for the alarms must be in us-west-2 too.
provider "aws" {
  alias  = "global_accelerator"
  region = "us-west-2"
}

# Two Regions behind one accelerator: HTTPS to load balancers in us-east-1 and eu-west-1
# (eu-west-1 dialled to 50 %), plus a UDP listener to Elastic IPs in ap-southeast-2 with
# EC2-style health checks. Flow logs and alarms are on.
module "global_accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  providers = {
    aws = aws.global_accelerator
  }

  application = "shop"
  environment = "prod"
  name        = "edge"

  accelerator = {
    ip_address_type = "IPV4"
  }

  listeners = {
    https = {
      protocol        = "TCP"
      client_affinity = "SOURCE_IP"
      port_ranges     = [{ from_port = 443, to_port = 443 }]
      endpoint_groups = {
        "us-east-1" = {
          endpoints = {
            web = {
              arn                            = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef"
              weight                         = 200
              client_ip_preservation_enabled = true
            }
            canary = {
              arn    = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-canary/fedcba9876543210"
              weight = 10
            }
          }
        }
        "eu-west-1" = {
          traffic_dial_percentage = 50
          endpoints = {
            web = {
              arn                            = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef"
              client_ip_preservation_enabled = true
            }
          }
        }
      }
    }
    game = {
      protocol    = "UDP"
      port_ranges = [{ from_port = 7000, to_port = 7010 }]
      endpoint_groups = {
        "ap-southeast-2" = {
          endpoints = {
            a = { arn = "arn:aws:ec2:ap-southeast-2:111122223333:elastic-ip/eipalloc-0123456789abcdef0" }
            b = { arn = "arn:aws:ec2:ap-southeast-2:111122223333:elastic-ip/eipalloc-0123456789abcdef1" }
          }
          # UDP listeners are health checked over TCP on this port.
          health_check = {
            port             = 7100
            interval_seconds = 10
            threshold_count  = 3
          }
        }
      }
    }
  }

  flow_logs = {
    s3_bucket = "shop-prod-ga-flow-logs"
    s3_prefix = "global-accelerator/edge"
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-west-2:111122223333:shop-prod-ops"
  }

  tags = {
    Team = "platform"
  }
}

output "dns_name" {
  value = module.global_accelerator.dns_name
}

output "hosted_zone_id" {
  value = module.global_accelerator.hosted_zone_id
}

output "listener_arns" {
  value = module.global_accelerator.listener_arns
}

output "endpoint_group_arns" {
  value = module.global_accelerator.endpoint_group_arns
}

output "flow_logs_bucket_policy_json" {
  value = module.global_accelerator.flow_logs_bucket_policy_json
}
