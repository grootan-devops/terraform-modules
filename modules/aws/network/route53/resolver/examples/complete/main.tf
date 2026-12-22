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

variable "vpc_id" {
  description = "Hub VPC that hosts both endpoints (default tenancy)."
  type        = string
}

variable "subnet_ids" {
  description = "Three private subnets of vpc_id, one per Availability Zone."
  type        = list(string)
}

variable "spoke_vpc_ids" {
  description = "Other VPCs in this account that resolve on-premises names through the hub, keyed by a stable key."
  type        = map(string)
  default     = {}
}

variable "alarm_topic_arn" {
  description = "SNS topic ARN that receives alarm notifications."
  type        = string
}

variable "network_security_group_id" {
  description = "Extra security group (sg-...) attached to both endpoints, for example a shared monitoring group."
  type        = string
}

data "aws_caller_identity" "current" {}

locals {
  # S1: the key policy names the exact query log group the module creates.
  query_log_group_arn = "arn:aws:logs:us-east-1:${data.aws_caller_identity.current.account_id}:log-group:/aws/route53resolver/dns-prod-hub/query-logs"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "dns"
  environment = "prod"
  name        = "dns-logs"

  service_principals = {
    querylogs = {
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
      encryption_context = { "aws:logs:arn" = local.query_log_group_arn }
    }
  }
}

# A DNS hub: inbound for on-premises clients (Do53 and DoH), outbound for forwarding to on-premises,
# fixed inbound addresses so on-premises forwarders keep working across endpoint replacement.
module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "dns"
  environment = "prod"
  name        = "hub"
  kms_key_arn = module.kms.arn

  tags = { CostCentre = "platform" }

  network = {
    vpc_id                        = var.vpc_id
    subnet_ids                    = var.subnet_ids
    additional_security_group_ids = [var.network_security_group_id]
  }

  inbound = {
    create              = true
    protocols           = ["Do53", "DoH"]
    allowed_cidr_blocks = ["192.168.0.0/16"]
    ip_addresses        = [{ ip = "10.20.16.53" }, { ip = "10.20.32.53" }, { ip = "10.20.48.53" }]
  }

  outbound = {
    create                     = true
    target_name_server_metrics = true
  }

  rules = {
    corp = {
      domain_name = "corp.example.com"
      target_ips  = [{ ip = "192.168.10.10" }, { ip = "192.168.20.10", port = 5353 }]
      vpc_ids     = var.spoke_vpc_ids
    }
    corp-aws = {
      domain_name = "aws.corp.example.com"
      type        = "SYSTEM"
      vpc_ids     = var.spoke_vpc_ids
    }
  }

  logging = {
    retention_in_days = 365
    vpc_ids           = var.spoke_vpc_ids
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { outbound_capacity_status = 2 }
  }
}

output "inbound_ip_addresses" {
  description = "Point on-premises conditional forwarders for AWS-hosted names at these addresses."
  value       = module.resolver.endpoint_ip_addresses["inbound"]
}

output "rule_arns" {
  description = "Rule ARNs to share with other accounts through security/ram."
  value       = module.resolver.rule_arns
}

output "query_log_group_arn" {
  description = "Query log group, encrypted with the key from security/kms."
  value       = module.resolver.log_group_arn
}
