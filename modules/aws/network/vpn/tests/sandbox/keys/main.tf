terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "kms_key_arn" {
  description = "Key of the sandbox that encrypts the secret."
  type        = string
  nullable    = false
}

variable "secret_version" {
  description = "Number of the keys. A new number stores new keys in the same secret."
  type        = number
  nullable    = false
}

locals {
  keys = {
    for index, tunnel in ["tunnel1", "tunnel2"] :
    tunnel => "${["a", "b"][index]}${substr(sha256("${tunnel}-${var.secret_version}-${var.kms_key_arn}"), 0, 30)}"
  }
}

module "secret" {
  source = "../../../../../security/secrets-manager"

  application             = "vpn-sbx"
  environment             = "dev"
  name                    = "keys"
  kms_key_arn             = var.kms_key_arn
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "keys" {
  secret_id                = module.secret.id
  secret_string_wo         = jsonencode(local.keys)
  secret_string_wo_version = var.secret_version
}

output "arn" {
  description = "ARN of the secret, when it has a value."
  value       = aws_secretsmanager_secret_version.keys.secret_id
}

output "version_id" {
  description = "ID of the version with these keys."
  value       = aws_secretsmanager_secret_version.keys.version_id
}
