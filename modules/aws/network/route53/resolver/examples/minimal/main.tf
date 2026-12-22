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

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets logs.us-east-1.amazonaws.com use it for /aws/route53resolver/dns-dev-hub/query-logs (statement S1 in the module README)."
  type        = string
}

variable "vpc_id" {
  description = "VPC that hosts the outbound endpoint (default tenancy)."
  type        = string
}

variable "subnet_ids" {
  description = "Two or more private subnets of vpc_id in at least two Availability Zones."
  type        = list(string)
}

# An outbound endpoint across two AZs that forwards corp.example.com to two on-premises DNS servers
# for the hosting VPC. Query logging is on (module log group, 90 days); alarms are off.
module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "dns"
  environment = "dev"
  name        = "hub"
  kms_key_arn = var.kms_key_arn

  network  = { vpc_id = var.vpc_id, subnet_ids = var.subnet_ids }
  outbound = { create = true }

  rules = {
    corp = {
      domain_name = "corp.example.com"
      target_ips  = [{ ip = "192.0.2.10" }, { ip = "192.0.2.11" }]
      vpc_ids     = { hub = var.vpc_id }
    }
  }
}

output "outbound_endpoint_ip_addresses" {
  description = "Addresses the on-premises firewall must accept DNS from."
  value       = module.resolver.endpoint_ip_addresses["outbound"]
}

output "rule_arns" {
  description = "Rule ARNs to share with other accounts through security/ram."
  value       = module.resolver.rule_arns
}
