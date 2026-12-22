# Composition test, plan only, mock provider only (no AWS calls, account 111122223333):
# security/kms -> database/dynamodb, with the reader and writer roles in the key policy
# (decrypt_only_arns, KP3 and KP4) and in the table resource policy.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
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

  # The table's inline key check reads the composed key.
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
}

# The key ARN and the Kinesis stream ARN are unknown at plan: the table's inline key check is
# deferred to apply and the plan still succeeds. The Kinesis destination's count comes from the
# static kinesis.enabled switch, so an unknown stream ARN does not fail the plan ("Invalid count
# argument"). A dependency cycle between the key and the table would also fail this run.
run "plans_with_unknown_key_arn" {
  command = plan

  assert {
    condition     = output.table.name == "shop-dev-orders"
    error_message = "The table plans with an unknown key ARN."
  }

  assert {
    condition     = local.decrypt_only_arns == { reader = output.reader_role_arn, writer = output.writer_role_arn }
    error_message = "KP3 and KP4: the key policy gives kms:Decrypt to the table's reader and writer roles."
  }

  assert {
    condition     = aws_kinesis_stream.changes.name == "shop-dev-orders-changes"
    error_message = "The stream fed to the table is created in the same plan, so its ARN is unknown."
  }
}

# Same composition with the key ARN known at plan, so later runs can feed it to the table.
run "key_arn_known" {
  command = plan

  override_resource {
    target          = module.kms.aws_kms_key.this
    override_during = plan
    values = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "security/kms exports the key ARN."
  }
}

# The key is created in the same plan, so Terraform defers the table's key check and its kms_key_arn
# output to apply. This run plans the table module as the root with the composed key ARN and reads
# the key back, the way it runs once the key exists.
run "table_reads_back_key" {
  command = plan

  module {
    source = "../../.."
  }

  variables {
    application      = "shop"
    environment      = "dev"
    name             = "orders"
    kms_key_arn      = run.key_arn_known.kms_key_arn
    key              = { hash = { name = "pk", type = "S" } }
    reader_role_arns = { api = run.key_arn_known.reader_role_arn }
    writer_role_arns = { ingest = run.key_arn_known.writer_role_arn }
  }

  assert {
    condition     = output.kms_key_arn == run.key_arn_known.kms_key_arn
    error_message = "The table's kms_key_arn output equals the key module's arn."
  }

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].enabled && aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == run.key_arn_known.kms_key_arn
    error_message = "The table is encrypted with the composed key."
  }

  assert {
    condition = toset(flatten([
      for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement.Principal.AWS
    ])) == toset([run.key_arn_known.reader_role_arn, run.key_arn_known.writer_role_arn])
    error_message = "The table policy names the same roles the key policy gives kms:Decrypt."
  }
}
