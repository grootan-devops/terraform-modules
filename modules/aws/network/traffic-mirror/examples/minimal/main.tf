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

# One NLB target, one filter that accepts HTTPS between two CIDRs, and one session from a source ENI.
module "traffic_mirror" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "ids"

  targets = {
    sensor = {
      network_load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/ids-sensors/0123456789abcdef0"
    }
  }

  filters = {
    web = {
      inbound_rules = {
        https = {
          rule_number            = 100
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "10.0.0.0/16"
          destination_cidr_block = "10.0.0.0/16"
          destination_port_range = { from_port = 443, to_port = 443 }
        }
      }
    }
  }

  sessions = {
    web-app = {
      network_interface_id = "eni-0123456789abcdef0"
      target               = "sensor"
      filter               = "web"
      session_number       = 1
    }
  }
}

output "session_ids" {
  description = "Mirror session IDs keyed by session name."
  value       = module.traffic_mirror.session_ids
}
