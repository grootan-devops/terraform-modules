# Sandbox integration test. Applies real resources in two accounts; run only in sandbox accounts:
#
#   terraform test -test-directory=tests/sandbox -filter=tests/sandbox/integration.tftest.hcl \
#     -var 'sandbox_resource_arn=<shareable resource ARN owned by the sharer account>' \
#     -var 'sandbox_ou_arn=<OU ARN in the sharer organization>' \
#     -var 'receiver_account_id=<12-digit account outside the organization>'
#
# Credentials: the default provider is the sharer (owning) account; provider aws.receiver is the
# receiving account (set AWS_PROFILE per provider, or edit the blocks below to assume roles).
# The sharer's organization must have RAM sharing with AWS Organizations enabled for the OU share.
#
# Checks (spec section 8, OQ-8): a share with an OU principal; an external share whose invitation
# the receiving account accepts; teardown deletes the shares (access is revoked).

provider "aws" {}

provider "aws" {
  alias = "receiver"
}

variable "sandbox_resource_arn" {
  description = "Shareable resource (for example a subnet or Route 53 Resolver rule) owned by the sharer account."
  type        = string
}

variable "sandbox_ou_arn" {
  description = "OU ARN in the sharer account's organization."
  type        = string
}

variable "receiver_account_id" {
  description = "Account outside the sharer's organization that accepts the invitation."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "ram-it"
}

run "sharer" {
  variables {
    tags = {
      Purpose = "sandbox-integration"
    }
    shares = {
      ou = {
        resource_arns = [var.sandbox_resource_arn]
        principals    = [var.sandbox_ou_arn]
      }
      external = {
        allow_external_principals = true
        resource_arns             = [var.sandbox_resource_arn]
        principals                = [var.receiver_account_id]
      }
    }
  }

  assert {
    condition     = length(output.share_arns) == 2 && startswith(output.share_arns["ou"], "arn:")
    error_message = "Both shares must be created."
  }

  assert {
    condition     = aws_ram_resource_share.this["external"].allow_external_principals == true && aws_ram_resource_share.this["ou"].allow_external_principals == false
    error_message = "Only the external share may allow external principals."
  }

  assert {
    condition     = lookup(aws_ram_resource_share.this["ou"].tags_all, "ManagedBy", "") == "Terraform" && lookup(aws_ram_resource_share.this["ou"].tags_all, "Purpose", "") == "sandbox-integration"
    error_message = "Shares must carry the mandatory and caller tags."
  }
}

run "receiver" {
  state_key = "receiver"
  providers = {
    aws = aws.receiver
  }

  variables {
    name = "ram-it-receiver"
    invitations = {
      external = {
        share_arn = run.sharer.share_arns["external"]
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share_accepter.this["external"].status == "ACTIVE"
    error_message = "The receiving account must accept the invitation."
  }

  assert {
    condition     = contains(aws_ram_resource_share_accepter.this["external"].resources, var.sandbox_resource_arn)
    error_message = "The accepted share must list the shared resource."
  }
}
