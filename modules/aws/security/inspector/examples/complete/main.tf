terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "management_role_arn" {
  description = "Role in the organization management account that may call inspector2:EnableDelegatedAdminAccount."
  type        = string
}

variable "member_account_ids" {
  description = "Organization member accounts to associate with the delegated administrator and scan."
  type        = set(string)
}

# The stack runs as the Inspector delegated administrator account.
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "management"
  region = "eu-west-1"

  assume_role {
    role_arn = var.management_role_arn
  }
}

data "aws_caller_identity" "admin" {}

# Management account instance: designates the delegated administrator for eu-west-1.
module "inspector_management" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"

  providers = {
    aws = aws.management
  }

  application = "security"
  environment = "prod"
  name        = "inspector-org"

  organization = {
    delegated_admin_account_id = data.aws_caller_identity.admin.account_id
  }
}

# Delegated administrator, own account: the provider enables the calling account alone, so the
# administrator's scanning is a separate instance. It is created first and removed last, after
# every member is disassociated.
module "inspector_admin_self" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "inspector-self"

  enabler = {
    create         = true
    account_ids    = [data.aws_caller_identity.admin.account_id]
    resource_types = ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE"]
  }

  depends_on = [module.inspector_management]
}

# Delegated administrator, members: associates members, auto-enables new members, enables scanning
# for every member, and keeps one accepted-risk suppression rule.
module "inspector_admin" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "inspector"

  enabler = {
    create         = true
    account_ids    = var.member_account_ids
    resource_types = ["EC2", "ECR", "LAMBDA", "LAMBDA_CODE"]
  }

  organization = {
    auto_enable = {
      ec2         = true
      ecr         = true
      lambda      = true
      lambda_code = true
    }
    member_account_ids = var.member_account_ids
  }

  filters = {
    accepted-openssl-cve = {
      action      = "SUPPRESS"
      description = "Accepted risk for one OpenSSL CVE on the legacy build image."
      reason      = "Risk accepted by the security owner until the image is retired."
      criteria = {
        vulnerability_id = [{ comparison = "EQUALS", value = "CVE-2024-0001" }]
        resource_type    = [{ comparison = "EQUALS", value = "AWS_ECR_CONTAINER_IMAGE" }]
      }
    }
    critical-sandbox = {
      description = "Saved view of critical findings in sandbox accounts."
      criteria = {
        severity       = [{ comparison = "EQUALS", value = "CRITICAL" }]
        finding_status = [{ comparison = "EQUALS", value = "ACTIVE" }]
      }
    }
  }

  tags = {
    DataClassification = "internal"
  }

  depends_on = [module.inspector_admin_self]
}

output "member_relationship_status" {
  description = "Member account ID to relationship status."
  value       = module.inspector_admin.member_relationship_status
}

output "filter_arns" {
  description = "Filter key to ARN."
  value       = module.inspector_admin.filter_arns
}
