terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# Home Region of the delegated administrator's Security Hub CSPM configuration.
provider "aws" {
  region = "us-east-1"
}

locals {
  fsbp = "arn:aws:securityhub:us-east-1::standards/aws-foundational-security-best-practices/v/1.0.0"
  cis  = "arn:aws:securityhub:us-east-1::standards/cis-aws-foundations-benchmark/v/3.0.0"
}

# Delegated administrator account instance. The management account runs its own instance with only
# organization.delegated_admin_account_id set (see the README).
module "security_hub_cspm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub-cspm?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "cspm"

  account = {
    enable_default_standards  = false
    auto_enable_controls      = true
    control_finding_generator = "SECURITY_CONTROL"
  }

  standards = [local.fsbp, local.cis]

  control_overrides = {
    "arn:aws:securityhub:us-east-1:210987654321:control/aws-foundational-security-best-practices/v/1.0.0/IAM.6" = {
      control_status  = "DISABLED"
      disabled_reason = "Root user access is removed by centralized root access management."
    }
  }

  organization = {
    configuration = {
      configuration_type = "CENTRAL"
    }

    finding_aggregator = {
      linking_mode      = "SPECIFIED_REGIONS"
      specified_regions = ["eu-west-1", "us-west-2"]
    }

    configuration_policies = {
      workloads-baseline = {
        description                  = "FSBP and CIS for every workload account; all controls on."
        service_enabled              = true
        enabled_standard_arns        = [local.fsbp, local.cis]
        disabled_control_identifiers = []
      }
      sandbox-off = {
        description     = "Security Hub CSPM off in throwaway sandbox accounts."
        service_enabled = false
      }
    }

    policy_associations = {
      "ou-abcd-11111111" = "workloads-baseline"
      "ou-abcd-22222222" = "sandbox-off"
      "123456789012"     = "SELF_MANAGED_SECURITY_HUB"
    }
  }
}

output "configuration_policy_arns" {
  value = module.security_hub_cspm.configuration_policy_arns
}

output "finding_aggregator_arn" {
  value = module.security_hub_cspm.finding_aggregator_arn
}
