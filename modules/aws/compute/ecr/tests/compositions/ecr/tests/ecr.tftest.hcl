# Plan-only composition test: security/kms, two security/iam/role roles and compute/ecr, wired the
# way a stack wires them. Mock providers only; no AWS call, account 111122223333.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/orders-dev-deployer"
      user_id    = "AROAEXAMPLEID:deployer"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }
}

# Same data, but every mock value is also applied during plan (Terraform 1.11 or later), so the
# wiring between the modules can be compared without an apply.
mock_provider "aws" {
  alias           = "planned"
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/orders-dev-deployer"
      user_id    = "AROAEXAMPLEID:deployer"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  # Read-back of the key by the module's inline key check, used by run "repository_plan".
  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-east-1:111122223333:repository/orders-dev-api"
      repository_url = "111122223333.dkr.ecr.us-east-1.amazonaws.com/orders-dev-api"
      registry_id    = "111122223333"
    }
  }
}

mock_provider "aws" {
  alias = "replica"
}

# Every role ARN and the key ARN are unknown at plan. The plan still succeeds, so the repository
# policy's for_each (driven by the length of the principal lists) is known at plan (R4), and the
# graph has no cycle: the key policy names the deployer, not the repository, and the roles take
# the identity policies while the repository policy takes the role ARNs.
run "unknown_arns_plan" {
  command = plan

  assert {
    condition     = output.ecr.name == "orders-dev-api"
    error_message = "The repository name is known at plan."
  }

  assert {
    condition     = output.repository_arn_for_key_policy == "arn:aws:ecr:us-east-1:111122223333:repository/orders-dev-api"
    error_message = "The encryption-context repository ARN is built from the deterministic name, without module outputs."
  }
}

run "wiring_plan" {
  command = plan

  providers = {
    aws         = aws.planned
    aws.replica = aws.replica
  }

  override_resource {
    target          = module.puller.aws_iam_role.this
    override_during = plan
    values          = { arn = "arn:aws:iam::111122223333:role/orders-dev-api-task-execution" }
  }

  override_resource {
    target          = module.pusher.aws_iam_role.this
    override_during = plan
    values          = { arn = "arn:aws:iam::111122223333:role/orders-dev-image-builder" }
  }

  # The module's inline key check reads a key that this plan creates, so Terraform defers that
  # read, and output.ecr.kms_key_arn, to apply; an override_data does not change that, and a test
  # cannot reference resources inside module.ecr. run "repository_plan" below therefore checks
  # the key wiring and the planned repository policy with the module as its root.

  assert {
    condition     = output.key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The key module's arn is known at plan; it is the value passed to compute/ecr as kms_key_arn."
  }

  assert {
    condition     = output.ecr.arn == output.repository_arn_for_key_policy
    error_message = "The repository ARN equals the ARN the key policy can name in kms:EncryptionContext:aws:ecr:arn."
  }

  assert {
    condition     = jsondecode(output.ecr.pull_policy_json).Statement[1].Resource == output.ecr.arn && jsondecode(output.ecr.push_policy_json).Statement[1].Resource == output.ecr.arn
    error_message = "The identity policies attached to the roles name the repository ARN."
  }

  assert {
    condition     = output.role_arns.puller == "arn:aws:iam::111122223333:role/orders-dev-api-task-execution" && output.role_arns.pusher == "arn:aws:iam::111122223333:role/orders-dev-image-builder"
    error_message = "The puller and pusher roles feed the repository policy."
  }
}

# Second stage of the same composition, plan only: compute/ecr as the root, with the key ARN and
# role ARNs the previous run's modules produced (a plan run cannot pass unknown values on, so the
# known values from "wiring_plan" are used). As the root, its resources can be asserted directly.
# Under mocks the key data source returns its mock ARN, which is the key module's mocked arn, so
# these assertions show that the module puts the key it reads back on the repository and on the
# kms_key_arn output. That a real read-back equals the key's ARN is checked by the sandbox test.
run "repository_plan" {
  command = plan

  module {
    source = "../../.."
  }

  providers = {
    aws = aws.planned
  }

  variables {
    application         = "orders"
    environment         = "dev"
    name                = "api"
    kms_key_arn         = run.wiring_plan.key_arn
    pull_principal_arns = [run.wiring_plan.role_arns.puller]
    push_principal_arns = [run.wiring_plan.role_arns.pusher]
  }

  assert {
    condition     = keys(aws_ecr_repository_policy.this) == ["policy"] && aws_ecr_repository_policy.this["policy"].repository == "orders-dev-api"
    error_message = "The repository policy is planned for the composed roles."
  }

  assert {
    condition     = [for statement in jsondecode(aws_ecr_repository_policy.this["policy"].policy).Statement : statement.Principal.AWS] == [[run.wiring_plan.role_arns.puller], [run.wiring_plan.role_arns.pusher]]
    error_message = "The planned policy grants pull to the puller role and push to the pusher role."
  }

  assert {
    condition     = aws_ecr_repository.this.encryption_configuration[0].kms_key == run.wiring_plan.key_arn
    error_message = "The repository is encrypted with the key module's arn."
  }

  assert {
    condition     = output.kms_key_arn == run.wiring_plan.key_arn
    error_message = "The kms_key_arn output equals the key module's arn."
  }
}
