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
  description = "Role in the organization management account that may call detective:EnableOrganizationAdminAccount."
  type        = string
}

variable "partner_role_arn" {
  description = "Role in an account outside the organization that is invited to the graph."
  type        = string
}

variable "partner_account_id" {
  description = "12-digit ID of the invited account outside the organization."
  type        = string
}

variable "partner_root_email" {
  description = "Root user email of the invited account. Stored in Terraform state."
  type        = string
}

# The stack runs as the Detective administrator account.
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

provider "aws" {
  alias  = "partner"
  region = "eu-west-1"

  assume_role {
    role_arn = var.partner_role_arn
  }
}

data "aws_caller_identity" "admin" {}

# Management account instance: designates the Detective administrator for eu-west-1.
module "detective_management" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  providers = {
    aws = aws.management
  }

  application = "security"
  environment = "prod"
  name        = "detective-org"

  organization = {
    admin_account_id = data.aws_caller_identity.admin.account_id
  }
}

# Administrator instance: owns the organization graph, enrolls new organization accounts, and
# invites one account outside the organization.
module "detective_admin" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  application = "security"
  environment = "prod"
  name        = "detective"

  graph = { create = true }

  organization = { auto_enable = true }

  members = {
    (var.partner_account_id) = {
      email_address = var.partner_root_email
      message       = "Invitation to the central security behavior graph."
    }
  }

  tags = {
    DataClassification = "confidential"
  }

  depends_on = [module.detective_management]
}

# Member-side instance in the invited account: accepts the invitation in the same Region.
module "detective_partner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"

  providers = {
    aws = aws.partner
  }

  application = "security"
  environment = "prod"
  name        = "detective-member"

  invitation = {
    accept    = true
    graph_arn = module.detective_admin.graph_arn
  }

  depends_on = [module.detective_admin]
}

output "graph_arn" {
  description = "ARN of the organization behavior graph."
  value       = module.detective_admin.graph_arn
}

output "member_statuses" {
  description = "Member account ID to membership status."
  value       = module.detective_admin.member_statuses
}
