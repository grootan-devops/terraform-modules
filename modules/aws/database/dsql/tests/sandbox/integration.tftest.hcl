# Sandbox integration test. Creates a real Aurora DSQL cluster that costs money (storage, DPUs) while
# it exists. Run only in a disposable sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_vpc_id=<vpc id>' \
#     -var 'sandbox_alarm_topic_arn=<SNS topic ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Before the run: create the key with security/kms in sandbox_region with KP1 (dsql.amazonaws.com,
# aws:SourceArn arn:aws:dsql:<region>:<account>:cluster/*) and KP2 (the applying role as key user).
#
# Facts to record from this run:
#   KP     run "create_cluster" succeeds with KP1 and KP2 only, and encryption_status reaches
#          ENABLED (aws dsql get-cluster --identifier <id>). If AWS needs the encryption-context
#          condition kms:EncryptionContext:aws:dsql:ClusterId, record it in the README.
#   Policy aws dsql get-cluster-policy --identifier <id> returns the deny with Resource "*". A psql
#          connection from outside a VPC is refused; through an interface endpoint in sandbox_vpc_id
#          it succeeds once run "vpc_allow_list" is applied.
#   Drift  After "create_cluster", terraform plan of the same configuration shows no changes.
#   Delete While deletion protection is on, terraform destroy fails; the last run sets force_destroy
#          so the test teardown can delete the cluster.
#   MR     Multi-Region peering is not exercised here (two concurrent stacks in two Regions are
#          needed); run "multi_region_plan" only plans it.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "dsqlsbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
}

run "create_cluster" {
  assert {
    condition     = startswith(output.arn, "arn:aws:dsql:${var.sandbox_region}:${var.sandbox_account_id}:cluster/") && length(output.id) == 26
    error_message = "The cluster ARN is in the sandbox account and Region and the identifier has 26 characters (the peer ARN pattern relies on it)."
  }

  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn && aws_dsql_cluster.this.kms_encryption_key == var.sandbox_kms_key_arn
    error_message = "The cluster is encrypted with the caller's key."
  }

  assert {
    condition     = aws_dsql_cluster.this.deletion_protection_enabled && output.vpc_endpoint_service_name != ""
    error_message = "Deletion protection is on and AWS returned a VPC endpoint service name."
  }

  assert {
    condition     = aws_dsql_cluster_policy.this["this"].policy_version != ""
    error_message = "AWS accepted the default-deny cluster policy (Block Public Access passed)."
  }
}

run "vpc_allow_list" {
  variables {
    access = { allowed_vpc_ids = [var.sandbox_vpc_id] }
    alarms = { create = true, sns_topic_arn = var.sandbox_alarm_topic_arn }
  }

  assert {
    condition     = aws_dsql_cluster_policy.this["this"].policy_version != "" && length(output.alarm_arns) == 4
    error_message = "The VPC allow-list policy is accepted and the four alarms exist."
  }
}

run "multi_region_plan" {
  command = plan

  variables {
    multi_region = { witness_region = var.sandbox_region == "us-west-2" ? "us-east-1" : "us-west-2" }
  }

  assert {
    condition     = length(aws_dsql_cluster_peering.this) == 0
    error_message = "A multi-Region cluster without peers plans no peering (the witness change replaces the cluster; not applied)."
  }
}

# Last run: force_destroy so the test teardown can delete the protected cluster.
run "allow_teardown" {
  variables {
    access  = { allowed_vpc_ids = [var.sandbox_vpc_id] }
    cluster = { deletion_protection_enabled = true, force_destroy = true }
  }

  assert {
    condition     = aws_dsql_cluster.this.force_destroy
    error_message = "force_destroy is set before teardown."
  }
}
