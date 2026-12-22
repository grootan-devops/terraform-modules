# Sandbox integration test. Creates an ECR repository in a real account, encrypted with an
# existing KMS key. Run only in a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_puller_role_arn=<role ARN with pull_policy_json and no KMS permissions>' \
#     -var 'sandbox_pusher_role_arn=<role ARN with push_policy_json and no KMS permissions>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# The key is created beforehand (for example with security/kms) in sandbox_region: customer
# managed, SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT. The role running the test needs KP2
# (kms:CreateGrant with kms:GrantIsForAWSResource, kms:DescribeKey) on the key and KP3
# (kms:RetireGrant) in its own IAM policy; see the module README. The puller and pusher roles get
# no KMS permission (KP4).
#
# Manual checks after run "repository", before teardown (see the module README):
#   - Pushing the same tag twice fails with ImageTagAlreadyExistsException; a dev-* tag can be
#     pushed again (OQ-6).
#   - docker pull works from sandbox_puller_role_arn, which has pull_policy_json and no KMS
#     permission (OQ-4, OQ-10).
#   - docker push works from sandbox_pusher_role_arn with the five push actions only (OQ-9).
#   - The repository policy, which has no Resource element, was accepted (OQ-19).
#   - terraform plan right after apply shows no changes (R7).
#   - A different kms_key_arn plans a replacement; destroy with images fails while
#     repository.force_delete = false (R1, R2). This file sets force_delete = true so teardown
#     succeeds after the manual pushes.
#   - Creating a repository with an RSA_2048 ENCRYPT_DECRYPT key is refused by ECR (OQ-3); the
#     module rejects such a key at plan, so try it with the AWS CLI.

variable "sandbox_region" {
  description = "Region of the sandbox run."
  type        = string
}

variable "sandbox_account_id" {
  description = "Sandbox account ID (12 digits)."
  type        = string
}

variable "sandbox_kms_key_arn" {
  description = "ARN of an existing customer managed SYMMETRIC_DEFAULT ENCRYPT_DECRYPT key in sandbox_region whose policy gives the test role KP2."
  type        = string
}

variable "sandbox_puller_role_arn" {
  description = "Role with pull_policy_json attached and no KMS permission."
  type        = string
}

variable "sandbox_pusher_role_arn" {
  description = "Role with push_policy_json attached and no KMS permission."
  type        = string
}

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "ecrsbx"
  environment = "dev"
}

run "repository" {
  variables {
    name        = "itest"
    kms_key_arn = var.sandbox_kms_key_arn

    repository = {
      image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
      image_tag_mutability_exclusions = ["dev-*"]
      force_delete                    = true
    }

    pull_principal_arns = [var.sandbox_puller_role_arn]
    push_principal_arns = [var.sandbox_pusher_role_arn]
  }

  assert {
    condition     = aws_ecr_repository.this.encryption_configuration[0].encryption_type == "KMS" && aws_ecr_repository.this.encryption_configuration[0].kms_key == var.sandbox_kms_key_arn
    error_message = "ECR reports KMS encryption with sandbox_kms_key_arn."
  }

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE_WITH_EXCLUSION" && [for filter in aws_ecr_repository.this.image_tag_mutability_exclusion_filter : filter.filter] == ["dev-*"]
    error_message = "ECR reports immutable tags with the dev-* exclusion."
  }

  assert {
    condition     = aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push
    error_message = "ECR reports scan on push."
  }

  assert {
    condition     = output.repository_url == "${var.sandbox_account_id}.dkr.ecr.${var.sandbox_region}.amazonaws.com/ecrsbx-dev-itest"
    error_message = "repository_url is <account>.dkr.ecr.<region>.amazonaws.com/<name>."
  }

  assert {
    condition     = keys(aws_ecr_repository_policy.this) == ["policy"] && keys(aws_ecr_lifecycle_policy.this) == ["policy"]
    error_message = "The repository policy and the lifecycle policy exist."
  }

  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn
    error_message = "kms_key_arn is the key read back by the inline key check."
  }
}
