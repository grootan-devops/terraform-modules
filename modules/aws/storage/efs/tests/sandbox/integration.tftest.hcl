# Sandbox integration test. Creates a real file system, mount targets, an access point and alarms
# that cost money while they exist. Run only in a disposable sandbox account, never in CI by
# default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_subnet_ids=["subnet-...","subnet-..."]' \
#     -var 'sandbox_security_group_id=<sg-...>' \
#     -var 'sandbox_client_role_arn=<role ARN>' \
#     -var 'sandbox_sns_topic_arn=<topic ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Prerequisites, created beforehand in sandbox_region: the key with security/kms and statements KP1
# and KP2 from the module README (no client statement, KP3); two private subnets in different AZs
# of one VPC; a mount target security group (not the VPC default group) that allows TCP 2049 from
# a test client; a client role with no KMS permissions; an SNS topic.
#
# Facts this file checks, from the spec's open questions:
#   O1   put-backup-policy ENABLED succeeds in sandbox_region (run "regional").
#   O13  The policy lockout safety check accepts a policy that only allows client roles: the apply
#        of aws_efs_file_system_policy.this succeeds with bypass_policy_lockout_safety_check = false.
#   O20  The provider accepts every argument the module sets at 6.75.0.
#
# Checks done by hand after run "regional" (they need a client host or a second plan):
#   O22  A second `terraform plan` of the same inputs is empty (tags, the AWS system tag
#        aws:elasticfilesystem:default-backup, lifecycle block order).
#   O4   From an EC2 instance with the client role and amazon-efs-utils: `mount -t efs -o tls,iam`
#        succeeds without any KMS permission on the role (KP3 not needed); a mount without tls is
#        refused (TLS Deny); a mount with `accesspoint=<id>` succeeds and, for a role bound to the
#        access point, a mount without it is refused.
#   O1   The default vault aws/efs/automatic-backup-vault appears in AWS Backup; record its key.
#   O12  `aws cloudwatch list-metrics --namespace AWS/EFS --dimensions Name=FileSystemId,Value=<id>`
#        lists PercentIOLimit, MeteredIOBytes, PermittedThroughput and ClientConnections; note which
#        metrics are emitted with no client activity.
#   R1   Changing kms_key_arn to another key shows a replacement of aws_efs_file_system.this in the
#        plan (do not apply).
#   R6   A role recreated while the policy names it is locked out (documented, not tested).

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "efssbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  network = {
    subnets            = { for index, id in var.sandbox_subnet_ids : "az${index}" => id }
    security_group_ids = [var.sandbox_security_group_id]
  }
  access_points = {
    app = {
      posix_user = { uid = 1000, gid = 1000 }
      root_directory = {
        path          = "/app"
        creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" }
      }
    }
  }
  client_role_arns = {
    client = { arn = var.sandbox_client_role_arn, access = "write", access_point_key = "app" }
  }
}

# Regional file system, Elastic throughput, TLS-only policy with one access-point-bound client,
# native backup policy on.
run "regional" {
  assert {
    condition     = output.kms_key_arn == var.sandbox_kms_key_arn && aws_efs_file_system.this.kms_key_id == var.sandbox_kms_key_arn && aws_efs_file_system.this.encrypted
    error_message = "The file system is encrypted with the caller's key."
  }

  assert {
    condition     = output.dns_name == "${output.id}.efs.${var.sandbox_region}.amazonaws.com" && output.endpoint == output.dns_name
    error_message = "dns_name is <fs-id>.efs.<region>.amazonaws.com and endpoint equals it."
  }

  assert {
    condition     = length(output.mount_target_ids) == length(var.sandbox_subnet_ids)
    error_message = "One mount target per subnet."
  }

  assert {
    condition     = startswith(output.access_point_arns["app"], "arn:aws:elasticfilesystem:${var.sandbox_region}:${var.sandbox_account_id}:access-point/fsap-")
    error_message = "The access point exists in the sandbox account and Region."
  }

  assert {
    condition     = [for statement in jsondecode(aws_efs_file_system_policy.this.policy).Statement : statement.Sid] == ["DenyInsecureTransport", "ClientWriteapp"]
    error_message = "The applied policy holds the TLS Deny and the grouped client Allow (lockout check accepted it)."
  }

  assert {
    condition     = aws_efs_backup_policy.this.backup_policy[0].status == "ENABLED"
    error_message = "The native backup policy is ENABLED in the sandbox Region."
  }
}

# Alarms through the alarm child, with notifications.
run "alarms" {
  variables {
    alarms = { create = true, sns_topic_arn = var.sandbox_sns_topic_arn }
  }

  assert {
    condition     = sort(keys(output.alarm_arns)) == sort(["client_connections", "percent_io_limit", "throughput_utilization"])
    error_message = "Elastic mode creates three alarms."
  }
}

# Native backups off (the path a caller takes with storage/backup); the resource stays.
run "backup_disabled" {
  variables {
    backup = { enabled = false }
  }

  assert {
    condition     = aws_efs_backup_policy.this.backup_policy[0].status == "DISABLED"
    error_message = "backup.enabled = false sets DISABLED."
  }
}
