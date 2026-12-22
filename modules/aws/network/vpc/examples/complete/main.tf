terraform {
  required_version = ">= 1.9.0"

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

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications."
  type        = string
}

variable "transit_gateway_id" {
  description = "Transit gateway (tgw-...) that carries traffic to the on-premises network."
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary policy ARN for the flow log role, or null."
  type        = string
  default     = null
}

data "aws_caller_identity" "current" {}

locals {
  flow_log_group_arn = "arn:aws:logs:us-east-1:${data.aws_caller_identity.current.account_id}:log-group:/aws/vpc/orders-prod-core/flow-logs"
}

# The key policy lets CloudWatch Logs use the key for this one log group (KP1 in the module README).
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "prod"
  name        = "network"

  service_principals = {
    flowlogs = {
      service = "logs.us-east-1.amazonaws.com"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:DescribeKey",
      ]
      encryption_context = { "aws:logs:arn" = local.flow_log_group_arn }
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application              = "orders"
  environment              = "prod"
  name                     = "core"
  kms_key_arn              = module.kms.arn
  permissions_boundary_arn = var.permissions_boundary_arn
  cidr_block               = "10.20.0.0/16"

  tags = {
    CostCentre = "platform"
  }

  ha = {
    multi_az = true
    az_count = 3
  }

  subnets = {
    public = {
      cidrs = ["10.20.0.0/24", "10.20.1.0/24", "10.20.2.0/24"]
      tags  = { "kubernetes.io/role/elb" = "1" }
    }
    private = {
      cidrs = ["10.20.16.0/20", "10.20.32.0/20", "10.20.48.0/20"]
      tags  = { "kubernetes.io/role/internal-elb" = "1" }
    }
    intra = {
      cidrs = ["10.20.64.0/24", "10.20.65.0/24", "10.20.66.0/24"]
    }
  }

  # One zonal NAT gateway per AZ, so an AZ outage does not cut egress for the others.
  nat = {
    mode = "per_az"
  }

  # Amazon-provided /56, a /64 per subnet, and outbound-only IPv6 for the private tier through an
  # egress-only internet gateway.
  ipv6 = {
    enabled      = true
    egress_tiers = ["private"]
  }

  routes = {
    private = {
      onprem = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = var.transit_gateway_id }
    }
    intra = {
      onprem = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = var.transit_gateway_id }
    }
  }

  nacl = {
    public = {
      https = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 443, to_port = 443 }
      http  = { rule_number = 110, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 80, to_port = 80 }
    }
    intra = {
      onprem-in  = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "192.168.0.0/16", from_port = 443, to_port = 443 }
      onprem-out = { rule_number = 100, egress = true, protocol = "tcp", rule_action = "allow", cidr_block = "192.168.0.0/16", from_port = 1024, to_port = 65535 }
    }
  }

  dhcp_options = {
    create              = true
    domain_name         = "ec2.internal"
    domain_name_servers = ["AmazonProvidedDNS"]
  }

  endpoints = {
    gateway = {
      s3       = {}
      dynamodb = { route_table_tiers = ["private", "intra"] }
    }
    interface = {
      services = {
        ssm         = {}
        ssmmessages = {}
        ec2messages = {}
        logs        = {}
        "ecr.api"   = {}
        "ecr.dkr"   = {}
      }
    }
  }

  logging = {
    retention_in_days = 365
  }

  encryption_control = {
    create = true
    mode   = "monitor"
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
  }
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.id
}

output "subnet_ids" {
  description = "Subnet IDs per tier."
  value       = module.vpc.subnet_ids
}

output "flow_log_role_arn" {
  description = "Flow log role ARN; add it to the key policy in a later apply if the sandbox shows KP3 is needed."
  value       = module.vpc.role_arn
}
