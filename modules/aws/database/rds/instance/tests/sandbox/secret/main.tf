terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "application" {
  description = "First part of the name of the secret."
  type        = string
}

variable "environment" {
  description = "Second part of the name of the secret."
  type        = string
}

variable "name" {
  description = "Last part of the name of the secret."
  type        = string
}

variable "kms_key_arn" {
  description = "Key of the secret."
  type        = string
  nullable    = false
}

locals {
  secret_name = "${var.application}-${var.environment}-${var.name}"
  tags        = { Application = var.application, Environment = var.environment, Name = local.secret_name, ManagedBy = "Terraform" }
}

ephemeral "aws_secretsmanager_random_password" "this" {
  password_length     = 32
  exclude_punctuation = true
}

resource "aws_secretsmanager_secret" "this" {
  name                    = local.secret_name
  description             = "Password for the sandbox test of database/rds/instance"
  kms_key_id              = var.kms_key_arn
  recovery_window_in_days = 0
  tags                    = local.tags
}

resource "aws_secretsmanager_secret_version" "this" {
  secret_id                = aws_secretsmanager_secret.this.id
  secret_string_wo         = jsonencode({ password = ephemeral.aws_secretsmanager_random_password.this.random_password })
  secret_string_wo_version = 1
}

output "arn" {
  description = "ARN of the secret, when it has a value."
  type        = string
  value       = aws_secretsmanager_secret_version.this.secret_arn
}
