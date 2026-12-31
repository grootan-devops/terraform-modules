terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "secret_arn" {
  description = "Secret that gets a password, so that a database can use it."
  type        = string
  nullable    = false
}

ephemeral "aws_secretsmanager_random_password" "this" {
  password_length     = 32
  exclude_punctuation = true
}

resource "aws_secretsmanager_secret_version" "first" {
  secret_id                = var.secret_arn
  secret_string_wo         = jsonencode({ username = "root1", password = ephemeral.aws_secretsmanager_random_password.this.random_password })
  secret_string_wo_version = 1
}

output "arn" {
  description = "ARN of the secret, when it has a value."
  type        = string
  value       = aws_secretsmanager_secret_version.first.secret_arn
}
