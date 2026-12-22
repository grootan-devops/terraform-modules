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

# Two targets (a sensor NLB and a GWLB endpoint), two filters with explicit reject-by-default rules, and
# sessions from two source ENIs. Rules are numbered per direction; the last accept rule is narrow.
module "traffic_mirror" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "ids"

  targets = {
    sensor = {
      description               = "IDS sensor fleet behind an internal NLB"
      network_load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/ids-sensors/0123456789abcdef0"
    }
    inspection = {
      description                       = "GWLB endpoint in the inspection VPC"
      gateway_load_balancer_endpoint_id = "vpce-0123456789abcdef0"
    }
  }

  filters = {
    web = {
      description = "Web tier traffic"
      inbound_rules = {
        https = {
          rule_number            = 100
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "10.0.0.0/16"
          destination_cidr_block = "10.0.0.0/16"
          destination_port_range = { from_port = 443, to_port = 443 }
        }
        drop-rest = {
          rule_number            = 200
          rule_action            = "reject"
          source_cidr_block      = "0.0.0.0/0"
          destination_cidr_block = "0.0.0.0/0"
        }
      }
      outbound_rules = {
        https = {
          rule_number            = 100
          rule_action            = "accept"
          protocol               = 6
          source_cidr_block      = "10.0.0.0/16"
          destination_cidr_block = "10.0.0.0/16"
          source_port_range      = { from_port = 443, to_port = 443 }
        }
      }
    }
    dns = {
      network_services = ["amazon-dns"]
      inbound_rules = {
        dns = {
          rule_number            = 100
          rule_action            = "accept"
          protocol               = 17
          source_cidr_block      = "10.0.0.0/16"
          destination_cidr_block = "10.0.0.0/16"
          destination_port_range = { from_port = 53, to_port = 53 }
        }
      }
    }
  }

  sessions = {
    web-app-a = {
      description          = "Web tier, AZ a"
      network_interface_id = "eni-0123456789abcdef0"
      target               = "sensor"
      filter               = "web"
      session_number       = 1
    }
    web-app-b = {
      description          = "Web tier, AZ b"
      network_interface_id = "eni-0123456789abcdef1"
      target               = "sensor"
      filter               = "web"
      session_number       = 1
    }
    dns-resolver = {
      network_interface_id = "eni-0123456789abcdef2"
      target               = "inspection"
      filter               = "dns"
      session_number       = 1
    }
  }

  tags = {
    CostCentre = "security"
  }
}

output "session_ids" {
  description = "Mirror session IDs keyed by session name."
  value       = module.traffic_mirror.session_ids
}
