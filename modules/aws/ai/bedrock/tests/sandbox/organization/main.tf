terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_organizations_organization" "current" {}

output "id" {
  description = "Organization of the sandbox account, for shared_with.organization_id."
  type        = string
  value       = data.aws_organizations_organization.current.id
}
