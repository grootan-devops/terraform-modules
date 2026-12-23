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

module "traffic_mirror" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "mirror"

  filters = {
    all = {
      ingress_rules = {
        all = { rule_number = 100, rule_action = "accept", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" }
      }
      egress_rules = {
        all = { rule_number = 100, rule_action = "accept", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" }
      }
    }
  }

  sessions = {
    app = {
      network_interface_id = "eni-0123456789abcdef0"
      session_number       = 1
      filter               = "all"
      target_id            = "tmt-0123456789abcdef0"
    }
  }
}

output "session_ids" {
  description = "ID of each mirror session."
  value       = module.traffic_mirror.session_ids
}
