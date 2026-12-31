variables {
  application        = "shop"
  environment        = "dev"
  name               = "main"
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  subnets            = { eu-west-1a = "subnet-0123456789abcdef0", eu-west-1b = "subnet-0123456789abcdef1" }
  security_group_ids = ["sg-0123456789abcdef0"]
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_efs_file_system" {
    defaults = { id = "fs-0123456789abcdef0", arn = "arn:aws:elasticfilesystem:eu-west-1:111122223333:file-system/fs-0123456789abcdef0", dns_name = "fs-0123456789abcdef0.efs.eu-west-1.amazonaws.com" }
  }

  mock_resource "aws_efs_access_point" {
    defaults = { arn = "arn:aws:elasticfilesystem:eu-west-1:111122223333:access-point/fsap-0123456789abcdef0" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_efs_file_system.this.encrypted && aws_efs_file_system.this.kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_efs_file_system.this.throughput_mode == "elastic" && aws_efs_file_system.this.protection[0].replication_overwrite == "ENABLED"
    error_message = "Encrypted, in three zones, and nobody may overwrite it."
  }

  assert {
    condition     = jsonencode([for policy in aws_efs_file_system.this.lifecycle_policy : compact([policy.transition_to_ia, policy.transition_to_archive])]) == jsonencode([["AFTER_90_DAYS"], ["AFTER_30_DAYS"]]) || jsonencode([for policy in aws_efs_file_system.this.lifecycle_policy : compact([policy.transition_to_ia, policy.transition_to_archive])]) == jsonencode([["AFTER_30_DAYS"], ["AFTER_90_DAYS"]])
    error_message = "Unused files must move."
  }

  assert {
    condition     = jsondecode(aws_efs_file_system_policy.this.policy).Statement[0].Effect == "Deny" && jsondecode(aws_efs_file_system_policy.this.policy).Statement[0].Condition.Bool["aws:SecureTransport"][0] == "false" && !contains(jsondecode(aws_efs_file_system_policy.this.policy).Statement[1].Action, "elasticfilesystem:ClientRootAccess")
    error_message = "Only TLS, and root is nobody."
  }

  assert {
    condition     = jsonencode(keys(output.mount_target_ids)) == jsonencode(["eu-west-1a", "eu-west-1b"]) && aws_efs_backup_policy.this.backup_policy[0].status == "ENABLED"
    error_message = "An entrance in each zone, and a backup."
  }

  assert {
    condition     = length(aws_efs_access_point.this) + length(aws_efs_replication_configuration.this) + length(output.alarm_arns) == 0 && output.replica_id == null
    error_message = "Everything else is off."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    ip_type           = "dualstack"
    throughput        = { mode = "bursting" }
    move_unused_files = { after_days = 1, archive_after_days = 0, back_on_access = true }
    automatic_backup  = false
    access_points     = { app = {}, reports = { path = "/data/reports", uid = 5, gid = 6, secondary_gids = [7], permissions = "0700" } }
    clients = {
      app    = { role_arns = ["arn:aws:iam::111122223333:role/app"], root = true }
      report = { role_arns = ["arn:aws:iam::444455556666:role/report"], write = false, access_point = "reports" }
    }
    replica                = { region = "eu-central-1" }
    allow_becoming_replica = true
    alarms                 = { create = true, disabled = ["stored_bytes"] }
  }

  assert {
    condition     = aws_efs_mount_target.this["eu-west-1a"].ip_address_type == "DUAL_STACK" && length(aws_efs_file_system.this.lifecycle_policy) == 2 && aws_efs_file_system.this.protection[0].replication_overwrite == "DISABLED" && aws_efs_backup_policy.this.backup_policy[0].status == "DISABLED"
    error_message = "The settings must reach AWS."
  }

  assert {
    condition     = aws_efs_access_point.this["app"].root_directory[0].path == "/app" && aws_efs_access_point.this["reports"].root_directory[0].creation_info[0].permissions == "0700" && aws_efs_access_point.this["reports"].posix_user[0].uid == 5
    error_message = "Each app has its folder and user."
  }

  assert {
    condition     = length(jsondecode(aws_efs_file_system_policy.this.policy).Statement) == 3 && contains(jsondecode(aws_efs_file_system_policy.this.policy).Statement[1].Action, "elasticfilesystem:ClientRootAccess") && jsonencode(jsondecode(aws_efs_file_system_policy.this.policy).Statement[2].Action) == jsonencode(["elasticfilesystem:ClientMount"]) && length(jsondecode(aws_efs_file_system_policy.this.policy).Statement[2].Condition.StringEquals) == 1
    error_message = "Only the named roles, with only their rights."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["burst_credits", "io_limit", "replica_late"]) && aws_efs_replication_configuration.this[0].destination[0].region == "eu-central-1"
    error_message = "Alarms must fit the mode, and the copy exists."
  }
}

run "one_zone" {
  command   = apply
  state_key = "one"

  variables {
    one_zone          = "eu-west-1a"
    subnets           = { eu-west-1a = "subnet-0123456789abcdef0" }
    encryption        = "aws_key"
    kms_key_arn       = null
    throughput        = { mode = "provisioned", mib_per_second = 10 }
    move_unused_files = null
    allow_root        = true
    replica           = { region = "eu-central-1", file_system_id = "fs-0123456789abcdef1" }
  }

  assert {
    condition     = aws_efs_file_system.this.availability_zone_name == "eu-west-1a" && aws_efs_file_system.this.provisioned_throughput_in_mibps == 10 && length(aws_efs_file_system.this.lifecycle_policy) == 0 && length(data.aws_kms_key.this) == 0 && contains(jsondecode(aws_efs_file_system_policy.this.policy).Statement[1].Action, "elasticfilesystem:ClientRootAccess")
    error_message = "One zone with a fixed speed."
  }
}

run "access_point_for_everything" {
  command = plan

  variables {
    access_points = { all = { path = "/" } }
  }

  assert {
    condition     = aws_efs_access_point.this["all"].root_directory[0].path == "/" && aws_efs_access_point.this["all"].posix_user[0].uid == 1000
    error_message = "A function must be able to see all files."
  }
}

run "many_security_groups" {
  command = plan

  variables {
    security_group_ids = [for index in range(16) : format("sg-%017x", index)]
  }

  assert {
    condition     = length(aws_efs_mount_target.this["eu-west-1a"].security_groups) == 16
    error_message = "The limit is a quota of the VPC, at most 16."
  }
}

run "never_archive" {
  command = plan

  variables {
    move_unused_files = { archive_after_days = 0 }
  }

  assert {
    condition     = length(aws_efs_file_system.this.lifecycle_policy) == 1
    error_message = "0 must switch the archive off."
  }
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "subnets_fails" {
  command = plan

  variables {
    subnets = {}
  }

  expect_failures = [var.subnets]
}

run "subnets_one_zone_fails" {
  command = plan

  variables {
    one_zone = "eu-west-1a"
  }

  expect_failures = [var.subnets]
}

run "security_group_ids_fails" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "security_group_ids_count_fails" {
  command = plan

  variables {
    security_group_ids = [for index in range(17) : format("sg-%017x", index)]
  }

  expect_failures = [var.security_group_ids]
}

run "ip_type_fails" {
  command = plan

  variables {
    ip_type = "x"
  }

  expect_failures = [var.ip_type]
}

run "one_zone_name_fails" {
  command = plan

  variables {
    one_zone = "eu-west-1"
    subnets  = { a = "subnet-0123456789abcdef0" }
  }

  expect_failures = [var.one_zone]
}

run "throughput_fails" {
  command = plan

  variables {
    throughput = { mode = "provisioned" }
  }

  expect_failures = [var.throughput]
}

run "throughput_value_fails" {
  command = plan

  variables {
    throughput = { mode = "provisioned", mib_per_second = 0 }
  }

  expect_failures = [var.throughput]
}

run "move_unused_files_fails" {
  command = plan

  variables {
    move_unused_files = { after_days = 2 }
  }

  expect_failures = [var.move_unused_files]
}

run "clients_fails" {
  command = plan

  variables {
    clients = { a = { role_arns = ["x"] } }
  }

  expect_failures = [var.clients]
}

run "clients_access_point_fails" {
  command = plan

  variables {
    clients = { a = { role_arns = ["arn:aws:iam::111122223333:role/a"], access_point = "x" } }
  }

  expect_failures = [var.clients]
}

run "allow_root_fails" {
  command = plan

  variables {
    allow_root = true
    clients    = { a = { role_arns = ["arn:aws:iam::111122223333:role/a"] } }
  }

  expect_failures = [var.allow_root]
}

run "access_points_fails" {
  command = plan

  variables {
    access_points = { a = { path = "a" } }
  }

  expect_failures = [var.access_points]
}

run "access_points_permissions_fails" {
  command = plan

  variables {
    access_points = { a = { permissions = "999" } }
  }

  expect_failures = [var.access_points]
}

run "replica_fails" {
  command = plan

  variables {
    replica = {}
  }

  expect_failures = [var.replica]
}

run "replica_two_fails" {
  command = plan

  variables {
    replica = { region = "eu-central-1", file_system_id = "fs-0123456789abcdef1", one_zone = "eu-central-1a" }
  }

  expect_failures = [var.replica]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { io_limit = 0 } }
  }

  expect_failures = [var.alarms]
}

run "fixed_ips" {
  command = plan

  variables {
    ip_type   = "dualstack"
    fixed_ips = { eu-west-1a = { ipv4 = "10.0.10.10", ipv6 = "2001:db8::10" }, eu-west-1b = { ipv4 = "10.0.11.10" } }
  }

  assert {
    condition     = aws_efs_mount_target.this["eu-west-1a"].ip_address == "10.0.10.10" && aws_efs_mount_target.this["eu-west-1a"].ipv6_address == "2001:db8::10" && aws_efs_mount_target.this["eu-west-1b"].ip_address == "10.0.11.10"
    error_message = "Each entrance must have its own address."
  }
}

run "fixed_ips_ipv6_only" {
  command = plan

  variables {
    ip_type   = "ipv6"
    fixed_ips = { eu-west-1a = { ipv4 = null, ipv6 = "2001:db8::10" } }
  }

  assert {
    condition     = aws_efs_mount_target.this["eu-west-1a"].ipv6_address == "2001:db8::10"
    error_message = "An entrance with only IPv6 must take its address."
  }
}

run "fixed_ips_zone_fails" {
  command = plan

  variables {
    fixed_ips = { eu-west-1c = { ipv4 = "10.0.10.10" } }
  }

  expect_failures = [var.fixed_ips]
}

run "fixed_ips_address_fails" {
  command = plan

  variables {
    fixed_ips = { eu-west-1a = { ipv4 = "10.0.10.300" } }
  }

  expect_failures = [var.fixed_ips]
}

run "fixed_ips_empty_fails" {
  command = plan

  variables {
    fixed_ips = { eu-west-1a = {} }
  }

  expect_failures = [var.fixed_ips]
}

run "fixed_ips_type_fails" {
  command = plan

  variables {
    fixed_ips = { eu-west-1a = { ipv6 = "2001:db8::10" } }
  }

  expect_failures = [var.fixed_ips]
}
