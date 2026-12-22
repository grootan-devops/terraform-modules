# Sandbox integration test. Applies real resources; run only in a sandbox account with
#   terraform test -test-directory=tests/sandbox
# A plain terraform test never reads this directory. Not yet run.
#
# Prerequisites, passed as TF_VAR_<name>:
#   sandbox_kms_key_arn      Customer managed symmetric key built with only the README key policy statements
#                            K1 and K3; the deployer role gets kms:DescribeKey in its IAM policy (K2)
#                            for the domains it-vpc and it-cog (log group ARNs under
#                            /aws/opensearch/domains/osit-dev-it-vpc/ and .../osit-dev-it-cog/). This proves the
#                            documented key policy is sufficient.
#   sandbox_vpc_id           VPC with three private subnets in different Availability Zones.
#   sandbox_subnet_ids       Those three subnet IDs.
#   sandbox_client_sg_id     Security group allowed to reach the VPC domain on 443.
#   sandbox_master_user_arn  IAM role used as the FGAC master user.
#   sandbox_user_pool_id, sandbox_identity_pool_id
#                            Cognito pools for the Dashboards login run; the identity pool's authenticated
#                            role is sandbox_authenticated_role_arn.
#   sandbox_allowed_cidr     Caller CIDR for the public domain.
#
# Checks that need a person (record the result in the README open decisions):
#   OQ6  Delete AWSServiceRoleForAmazonOpenSearchService first in a fresh account and note whether
#        CreateDomain recreates it.
#   OQ8  In CloudWatch, confirm the AWS/ES ClientId dimension equals the account ID (alarm metrics resolve).
#   Plan after apply: run terraform plan -detailed-exitcode against the vpc_standby_domain inputs and
#        expect exit code 0; terraform test cannot assert an empty plan.

provider "aws" {}

variables {
  application = "osit"
  environment = "dev"
  kms_key_arn = var.sandbox_kms_key_arn
  fine_grained_access = {
    master_user_arn = var.sandbox_master_user_arn
  }
}

# Multi-AZ with standby in a VPC, every log type through the log-group-scoped policy (OQ7), alarms
# (OQ8), and a security group with no egress (OQ20).
run "vpc_standby_domain" {
  command = apply

  variables {
    name = "it-vpc"
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
    }
    network = {
      vpc_id                     = var.sandbox_vpc_id
      subnet_ids                 = var.sandbox_subnet_ids
      ingress_security_group_ids = [var.sandbox_client_sg_id]
    }
    logging = {
      log_types         = ["ES_APPLICATION_LOGS", "AUDIT_LOGS", "SEARCH_SLOW_LOGS", "INDEX_SLOW_LOGS"]
      retention_in_days = 1
    }
    alarms = {
      create = true
    }
  }

  assert {
    condition     = output.name == "osit-dev-it-vpc" && startswith(output.endpoint, "vpc-")
    error_message = "The VPC domain must exist with a VPC endpoint."
  }

  assert {
    condition     = length(output.log_group_arns) == 4 && length(aws_opensearch_domain.this.log_publishing_options) == 4
    error_message = "All four log types must publish to their log groups (log-group-scoped resource policy accepted)."
  }

  assert {
    condition     = length(aws_security_group.this[0].egress) == 0 && length(aws_security_group.this[0].ingress) == 1
    error_message = "The security group must have one HTTPS ingress rule and no egress."
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].multi_az_with_standby_enabled && aws_opensearch_domain.this.encrypt_at_rest[0].kms_key_id == output.kms_key_arn
    error_message = "Standby and encryption with the caller's key must be active."
  }

  assert {
    condition     = length(output.alarm_arns) == 20
    error_message = "With a dedicated master and no warm nodes, 20 alarms must exist."
  }
}

# Same inputs again: the domain must not be replaced and the key must still read back.
run "vpc_standby_domain_replan" {
  command = plan

  variables {
    name = "it-vpc"
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
    }
    network = {
      vpc_id                     = var.sandbox_vpc_id
      subnet_ids                 = var.sandbox_subnet_ids
      ingress_security_group_ids = [var.sandbox_client_sg_id]
    }
    logging = {
      log_types         = ["ES_APPLICATION_LOGS", "AUDIT_LOGS", "SEARCH_SLOW_LOGS", "INDEX_SLOW_LOGS"]
      retention_in_days = 1
    }
    alarms = {
      create = true
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.arn == run.vpc_standby_domain.arn && aws_opensearch_domain.this.domain_id == run.vpc_standby_domain.id
    error_message = "A re-plan with the same inputs must keep the same domain."
  }
}

# Public single-AZ domain with Cognito login: checks the Cognito role trust principal
# opensearchservice.amazonaws.com without source conditions (OQ9) and the public opt-in.
run "public_cognito_domain" {
  command   = apply
  state_key = "public_cognito"

  variables {
    name    = "it-cog"
    network = null
    cluster = {
      instance_count = 1
    }
    access = {
      public_endpoint_allowed = true
      source_cidrs            = [var.sandbox_allowed_cidr]
      principal_arns          = [var.sandbox_authenticated_role_arn, var.sandbox_master_user_arn]
    }
    cognito = {
      user_pool_id     = var.sandbox_user_pool_id
      identity_pool_id = var.sandbox_identity_pool_id
    }
    logging = {
      log_types = ["ES_APPLICATION_LOGS"]
    }
  }

  assert {
    condition     = output.security_group_id == null && output.role_arn != null && aws_opensearch_domain.this.cognito_options[0].enabled
    error_message = "The public domain must have no security group and Cognito login with the module's role."
  }
}
