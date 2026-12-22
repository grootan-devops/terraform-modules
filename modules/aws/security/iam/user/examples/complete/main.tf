terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "pgp_public_key" {
  description = "Base64 PGP public key of the person who receives the console password."
  type        = string
}

variable "ssh_public_key" {
  description = "ssh-rsa public key for CodeCommit."
  type        = string
}

variable "signing_certificate" {
  description = "PEM certificate, without its private key."
  type        = string
}

data "aws_caller_identity" "current" {}

module "user" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/user?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "legacy-tool"
  tags        = { Team = "payments" }

  path                     = "/tools/"
  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/workload-boundary"
  force_destroy            = false
  groups                   = ["orders-prod-support"]

  inline_policies = {
    read-exports = {
      statements = {
        ReadExports = {
          actions   = ["s3:GetObject"]
          resources = ["arn:aws:s3:::my-orders-exports/*"]
        }
      }
    }
  }

  managed_policy_arns = {
    bedrock = "arn:aws:iam::aws:policy/AmazonBedrockLimitedAccess"
  }

  remove_unlisted_inline_policies    = true
  keep_inline_policy_names           = ["security-scanner"]
  remove_unlisted_policy_attachments = true
  keep_policy_arns                   = ["arn:aws:iam::aws:policy/SecurityAudit"]

  login_profile = {
    pgp_key                 = var.pgp_public_key
    password_length         = 24
    password_reset_required = true
  }

  service_credentials = {
    bedrock = {
      service_name    = "bedrock.amazonaws.com"
      expires_in_days = 30
    }

    git = {
      service_name = "codecommit.amazonaws.com"
      active       = true
    }
  }

  ssh_public_keys = {
    build-server = {
      public_key = var.ssh_public_key
      active     = true
    }
  }

  signing_certificates = {
    current = {
      certificate_body = var.signing_certificate
      active           = true
    }
  }
}

output "encrypted_password" {
  description = "Console password, encrypted for the owner of the PGP key."
  value       = module.user.encrypted_password
}
