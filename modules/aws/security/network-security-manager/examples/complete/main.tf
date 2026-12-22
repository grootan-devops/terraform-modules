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
  description = "ARN of a customer managed key for the VPC flow logs, as network/vpc requires."
  type        = string
}

# The VPC comes from network/vpc. Its ARN feeds the scope, so the policy follows the VPC.
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "core"
  kms_key_arn = var.kms_key_arn
  cidr_block  = "10.0.0.0/16"
  subnets = {
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
}

module "nsm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/network-security-manager?ref=<version>"

  application = "shop"
  environment = "prod"

  scopes = {
    core = {
      description = "Core VPC of the shop production estate"
      vpc_arns    = [module.vpc.arn]
    }
  }

  rules = {
    block-telnet = {
      firewall_type = "NetworkFirewall"
      type          = "STATEFUL"
      configuration = "drop tcp any any -> any 23 (msg:\"block telnet\"; sid:1000001; rev:1;)"
      description   = "Drop Telnet"
    }
  }

  templates = {
    baseline = {
      firewall_type = "NetworkFirewall"
      rule_keys     = ["block-telnet"]
      description   = "Baseline egress and ingress rules"
    }
  }

  policies = {
    baseline = {
      firewall_type       = "NetworkFirewall"
      priority            = 1
      template_key        = "baseline"
      remediation_enabled = false
      resources_clean_up  = false
      description         = "Baseline template for the core VPC"
    }
  }

  deployments = {
    core = {
      scope       = "core"
      policies    = ["baseline"]
      description = "Core VPC baseline"
    }
  }

  tags = {
    CostCenter = "security"
  }
}

output "deployment_arns" {
  value = module.nsm.deployment_arns
}
