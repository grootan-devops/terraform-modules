terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "user_pool_id" {
  description = "User pool that gets the client."
  type        = string
}

locals {
  name_prefix = "AmazonOpenSearchService-login-sbx-"
}

resource "aws_cognito_user_pool_client" "this" {
  name         = "${local.name_prefix}1"
  user_pool_id = var.user_pool_id

  # The module under test changes the client.
  lifecycle {
    ignore_changes = all
  }
}

output "id" {
  description = "ID of the client."
  value       = aws_cognito_user_pool_client.this.id
}

output "name_prefix" {
  description = "Start of the name of the client."
  value       = local.name_prefix
  depends_on  = [aws_cognito_user_pool_client.this]
}
