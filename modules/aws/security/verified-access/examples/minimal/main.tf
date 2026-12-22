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

# Verified Access instance with IAM Identity Center as the identity source, one group that permits
# the employees group, and one load-balancer endpoint. Logs to an existing log group.
module "verified_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-access?ref=<version>"

  application = "intranet"
  environment = "dev"
  name        = "access"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  trust_providers = {
    identity = {
      type                  = "iam-identity-center"
      policy_reference_name = "idc"
    }
  }

  groups = {
    staff = {
      policy_document = "permit(principal, action, resource) when { context.idc.groups.contains({\"id\": \"employees\"}) };"
    }
  }

  endpoints = {
    web = {
      group                  = "staff"
      type                   = "load-balancer"
      application_domain     = "intranet.example.com"
      endpoint_domain_prefix = "intranet"
      domain_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1f2e3d4c-5b6a-4978-8a9b-0c1d2e3f4a5b"
      port                   = 443
      protocol               = "https"
      load_balancer_arn      = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/intranet/0123456789abcdef"
      subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      security_group_ids     = ["sg-0123456789abcdef0"]
    }
  }

  logging = {
    cloudwatch_log_group_name = "/aws/verified-access/intranet-dev"
  }
}

output "endpoint_domains" {
  value = module.verified_access.endpoint_domains
}
