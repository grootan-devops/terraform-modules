terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "role_name" {
  description = "Name of the IAM role to read."
  type        = string
}

# Read-only: the sandbox test reads the proxy role's trust policy, which the role module does not
# output and a root test cannot reference inside a child module.
data "aws_iam_role" "this" {
  name = var.role_name
}

output "trust_policy" {
  description = "The role's trust policy, decoded."
  value       = jsondecode(data.aws_iam_role.this.assume_role_policy)
}
