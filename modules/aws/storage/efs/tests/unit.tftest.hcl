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

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      vpc_id = "vpc-0123456789abcdef0"
      name   = "orders-dev-shared-efs"
    }
  }

  mock_resource "aws_efs_file_system" {
    defaults = {
      id       = "fs-0123456789abcdef0"
      arn      = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
      dns_name = "fs-0123456789abcdef0.efs.us-east-1.amazonaws.com"
      # AWS returns an empty zone name for a Regional file system.
      availability_zone_name = ""
    }
  }

  mock_resource "aws_efs_access_point" {
    defaults = {
      id  = "fsap-0123456789abcdef0"
      arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0"
    }
  }

  mock_resource "aws_efs_mount_target" {
    defaults = {
      id = "fsmt-0123456789abcdef0"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-shared-mock"
    }
  }
}

# The second subnet sits in another AZ of the same VPC; runs override per instance where needed.
override_data {
  target = data.aws_subnet.this["az1"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1b"
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "shared"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network = {
    subnets = {
      az0 = "subnet-0a1b2c3d4e5f60001"
      az1 = "subnet-0a1b2c3d4e5f60002"
    }
    security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  }
}

# ---------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_efs_file_system.this.encrypted == true && aws_efs_file_system.this.kms_key_id == var.kms_key_arn
    error_message = "The file system is encrypted with the caller's key."
  }

  assert {
    condition     = aws_efs_file_system.this.performance_mode == "generalPurpose" && aws_efs_file_system.this.throughput_mode == "elastic" && aws_efs_file_system.this.provisioned_throughput_in_mibps == null
    error_message = "General Purpose mode and Elastic throughput by default; no provisioned amount."
  }

  assert {
    condition     = aws_efs_file_system.this.availability_zone_name == "" && aws_efs_file_system.this.creation_token != "orders-dev-shared"
    error_message = "A Regional file system sets no zone name, and the creation token is not the rendered name."
  }

  assert {
    condition     = aws_efs_file_system.this.protection[0].replication_overwrite == "ENABLED"
    error_message = "Replication overwrite protection is ENABLED."
  }

  assert {
    condition = (
      length(aws_efs_file_system.this.lifecycle_policy) == 2 &&
      aws_efs_file_system.this.lifecycle_policy[0].transition_to_ia == "AFTER_30_DAYS" &&
      aws_efs_file_system.this.lifecycle_policy[1].transition_to_primary_storage_class == "AFTER_1_ACCESS" &&
      alltrue([for policy in aws_efs_file_system.this.lifecycle_policy : policy.transition_to_archive == null])
    )
    error_message = "Default lifecycle: IA after 30 days, back to Standard after 1 access, no archive block."
  }

  assert {
    condition     = aws_efs_file_system.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-shared", ManagedBy = "Terraform" })
    error_message = "The file system carries the four governance tags and Name is the rendered name."
  }

  assert {
    condition     = aws_efs_backup_policy.this.backup_policy[0].status == "ENABLED"
    error_message = "The native backup policy is ENABLED by default."
  }

  assert {
    condition = (
      keys(aws_efs_mount_target.this) == ["az0", "az1"] &&
      aws_efs_mount_target.this["az0"].subnet_id == "subnet-0a1b2c3d4e5f60001" &&
      aws_efs_mount_target.this["az1"].subnet_id == "subnet-0a1b2c3d4e5f60002" &&
      alltrue([for mount_target in aws_efs_mount_target.this : mount_target.security_groups == toset(["sg-0a1b2c3d4e5f60001"])])
    )
    error_message = "One mount target per subnet label, each with the caller's groups."
  }

  assert {
    condition = (
      jsondecode(aws_efs_file_system_policy.this.policy).Version == "2012-10-17" &&
      length(jsondecode(aws_efs_file_system_policy.this.policy).Statement) == 1 &&
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[0] == {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "elasticfilesystem:*"
        Resource  = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }
    )
    error_message = "Without clients the policy holds only the TLS-only Deny on the file system ARN."
  }

  assert {
    condition     = aws_efs_file_system_policy.this.bypass_policy_lockout_safety_check == false
    error_message = "The policy lockout safety check is never bypassed."
  }

  assert {
    condition = (
      output.id == "fs-0123456789abcdef0" &&
      output.arn == "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0" &&
      output.name == "orders-dev-shared" &&
      output.kms_key_arn == var.kms_key_arn &&
      output.dns_name == "fs-0123456789abcdef0.efs.us-east-1.amazonaws.com" &&
      output.endpoint == output.dns_name
    )
    error_message = "Baseline outputs: id, arn, name, kms_key_arn, dns_name and endpoint (same as dns_name)."
  }

  assert {
    condition     = keys(output.mount_target_ids) == ["az0", "az1"] && output.access_point_ids == {} && output.access_point_arns == {} && output.alarm_arns == {}
    error_message = "mount_target_ids is keyed by label; access point maps and alarm_arns are empty."
  }
}

run "tags_governance" {
  command = plan

  variables {
    tags = merge(
      { Name = "caller", Application = "caller", Environment = "caller", ManagedBy = "caller" },
      { for index in range(42) : "extra${index}" => "value ${index}" },
    )
    access_points = {
      data = { posix_user = { uid = 1000, gid = 1000 } }
    }
  }

  assert {
    condition = (
      aws_efs_file_system.this.tags["Name"] == "orders-dev-shared" &&
      aws_efs_file_system.this.tags["Application"] == "orders" &&
      aws_efs_file_system.this.tags["Environment"] == "dev" &&
      aws_efs_file_system.this.tags["ManagedBy"] == "Terraform"
    )
    error_message = "Caller Name, Application, Environment and ManagedBy lose to the governance tags."
  }

  assert {
    condition     = length(aws_efs_file_system.this.tags) == 46 && aws_efs_file_system.this.tags["extra0"] == "value 0" && aws_efs_file_system.this.tags["extra41"] == "value 41"
    error_message = "Extra caller tags are kept; 46 caller tags pass."
  }

  assert {
    condition     = aws_efs_access_point.this["data"].tags["Name"] == "orders-dev-shared-data" && aws_efs_access_point.this["data"].tags["ManagedBy"] == "Terraform"
    error_message = "Access point Name is <rendered>-<key>; other governance tags are kept."
  }
}

run "rendered_name_boundary" {
  command = plan

  variables {
    application = format("a%063d", 0)
    environment = "staging"
    name        = format("n%063d", 0)
    access_points = {
      (format("k%031d", 0)) = { posix_user = { uid = 1000, gid = 1000 } }
    }
  }

  assert {
    condition     = length(aws_efs_access_point.this[format("k%031d", 0)].tags["Name"]) == 170
    error_message = "The longest access point Name tag (64 + staging + 64 + a 32-character key) is 170 characters, inside the 256 limit."
  }
}

run "clients_grouping" {
  command = apply

  variables {
    access_points = {
      data = { posix_user = { uid = 1000, gid = 1000 } }
      logs = { posix_user = { uid = 1001, gid = 1001 } }
    }
    client_role_arns = {
      app_reader   = { arn = "arn:aws:iam::111122223333:role/app-reader" }
      batch_reader = { arn = "arn:aws:iam::111122223333:role/batch-reader", access = "read" }
      app_writer   = { arn = "arn:aws:iam::111122223333:role/app-writer", access = "write", access_point_key = "data" }
      etl_writer   = { arn = "arn:aws:iam::000000000000:role/etl/etl-writer", access = "write", access_point_key = "data" }
      ops_root     = { arn = "arn:aws:iam::111122223333:role/ops-root", access = "root", access_point_key = "logs" }
    }
  }

  override_resource {
    target = aws_efs_access_point.this["data"]
    values = {
      id  = "fsap-0000000000000data"
      arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000data"
    }
  }

  override_resource {
    target = aws_efs_access_point.this["logs"]
    values = {
      id  = "fsap-0000000000000logs"
      arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000logs"
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_efs_file_system_policy.this.policy).Statement : statement.Sid] == ["DenyInsecureTransport", "ClientRead", "ClientRootlogs", "ClientWritedata"]
    error_message = "One Allow per distinct (access level, access point) group after the Deny, with Sids Client<Level>[<accesspointkey>]."
  }

  assert {
    condition = (
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[1].Principal.AWS == ["arn:aws:iam::111122223333:role/app-reader", "arn:aws:iam::111122223333:role/batch-reader"] &&
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[1].Action == ["elasticfilesystem:ClientMount"] &&
      !contains(keys(jsondecode(aws_efs_file_system_policy.this.policy).Statement[1].Condition), "StringEquals")
    )
    error_message = "ClientRead holds both readers, ClientMount only, and no access point condition."
  }

  assert {
    condition = (
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[2].Principal.AWS == ["arn:aws:iam::111122223333:role/ops-root"] &&
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[2].Action == ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite", "elasticfilesystem:ClientRootAccess"] &&
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[2].Condition.StringEquals["elasticfilesystem:AccessPointArn"] == "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000logs"
    )
    error_message = "ClientRootlogs grants mount, write and root access through the logs access point only."
  }

  assert {
    condition = (
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[3].Principal.AWS == ["arn:aws:iam::000000000000:role/etl/etl-writer", "arn:aws:iam::111122223333:role/app-writer"] &&
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[3].Action == ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"] &&
      jsondecode(aws_efs_file_system_policy.this.policy).Statement[3].Condition.StringEquals["elasticfilesystem:AccessPointArn"] == "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000data"
    )
    error_message = "ClientWritedata grants mount and write to both writers through the data access point only."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_efs_file_system_policy.this.policy).Statement :
      statement.Effect == "Deny" ? true : (
        statement.Condition.Bool["elasticfilesystem:AccessedViaMountTarget"] == "true" &&
        statement.Resource == "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0" &&
        !contains(statement.Principal.AWS, "*")
      )
    ])
    error_message = "Every Allow needs AccessedViaMountTarget = true, names the file system ARN and has no * principal."
  }

  assert {
    condition     = length(aws_efs_file_system_policy.this.policy) < 20000
    error_message = "The policy stays under the 20,000-character limit."
  }
}

run "one_zone" {
  command = plan

  variables {
    ha = { multi_az = false, availability_zone_name = "us-east-1a" }
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }

  assert {
    condition     = aws_efs_file_system.this.availability_zone_name == "us-east-1a" && keys(aws_efs_mount_target.this) == ["az0"]
    error_message = "One Zone: the file system carries the zone name and has a single mount target."
  }
}

run "bursting_throughput" {
  command = plan

  variables {
    throughput = { mode = "bursting" }
  }

  assert {
    condition     = aws_efs_file_system.this.throughput_mode == "bursting" && aws_efs_file_system.this.provisioned_throughput_in_mibps == null
    error_message = "bursting maps to throughput_mode and sends no provisioned amount."
  }
}

run "provisioned_throughput" {
  command = plan

  variables {
    throughput = { mode = "provisioned", provisioned_mibps = 1024 }
  }

  assert {
    condition     = aws_efs_file_system.this.throughput_mode == "provisioned" && aws_efs_file_system.this.provisioned_throughput_in_mibps == 1024
    error_message = "provisioned with 1024 MiB/s maps to the provider arguments."
  }
}

run "archive_on" {
  command = plan

  variables {
    lifecycle_policy = { transition_to_archive = "AFTER_90_DAYS" }
  }

  assert {
    condition = (
      length(aws_efs_file_system.this.lifecycle_policy) == 3 &&
      aws_efs_file_system.this.lifecycle_policy[0].transition_to_ia == "AFTER_30_DAYS" &&
      aws_efs_file_system.this.lifecycle_policy[1].transition_to_archive == "AFTER_90_DAYS" &&
      aws_efs_file_system.this.lifecycle_policy[2].transition_to_primary_storage_class == "AFTER_1_ACCESS"
    )
    error_message = "Elastic, Regional, IA 30 and archive 90 give three lifecycle blocks, one transition each."
  }
}

run "lifecycle_all_off" {
  command = plan

  variables {
    lifecycle_policy = { transition_to_ia = "NONE", transition_to_primary_storage_class = "NONE" }
  }

  assert {
    condition     = length(aws_efs_file_system.this.lifecycle_policy) == 0
    error_message = "NONE is never sent: with every transition off there is no lifecycle block."
  }
}

run "backup_off" {
  command = plan

  variables {
    backup = { enabled = false }
  }

  assert {
    condition     = aws_efs_backup_policy.this.backup_policy[0].status == "DISABLED"
    error_message = "backup.enabled = false keeps the resource with status DISABLED."
  }
}

run "alarms_on_elastic" {
  command = apply

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = sort(keys(output.alarm_arns)) == sort(["client_connections", "percent_io_limit", "throughput_utilization"])
    error_message = "Elastic mode creates percent_io_limit, throughput_utilization and client_connections, not burst_credit_balance."
  }

  assert {
    condition     = module.alarms[0].alarm_names == { client_connections = "orders-dev-shared-client_connections", percent_io_limit = "orders-dev-shared-percent_io_limit", throughput_utilization = "orders-dev-shared-throughput_utilization" }
    error_message = "Alarm names are <rendered>-<key>."
  }

  assert {
    condition = (
      local.alarms["percent_io_limit"].namespace == "AWS/EFS" &&
      local.alarms["percent_io_limit"].dimensions == { FileSystemId = "fs-0123456789abcdef0" } &&
      local.alarms["percent_io_limit"].threshold == 90 &&
      local.alarms["percent_io_limit"].comparison_operator == "GreaterThanOrEqualToThreshold" &&
      local.alarms["client_connections"].threshold == 20000 &&
      local.alarms["client_connections"].period == 60 &&
      local.alarms["throughput_utilization"].threshold == 80 &&
      local.alarms["throughput_utilization"].metric_queries["e1"].expression == "(m1/PERIOD(m1))*100/m2" &&
      local.alarms["throughput_utilization"].metric_queries["m1"].dimensions == { FileSystemId = "fs-0123456789abcdef0" } &&
      alltrue([for alarm in values(local.alarms) : alarm.treat_missing_data == "notBreaching" && alarm.evaluation_periods == 3 && alarm.datapoints_to_alarm == 3])
    )
    error_message = "Alarm definitions: AWS/EFS, FileSystemId dimension, default thresholds, metric math for throughput_utilization, notBreaching, 3 of 3."
  }
}

run "alarms_on_bursting" {
  command = apply

  variables {
    throughput = { mode = "bursting" }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["client_connections"]
      thresholds    = { burst_credit_balance = 1099511627776 }
    }
  }

  assert {
    condition     = sort(keys(output.alarm_arns)) == sort(["burst_credit_balance", "percent_io_limit", "throughput_utilization"])
    error_message = "Bursting mode adds burst_credit_balance; disabled skips client_connections."
  }

  assert {
    condition     = local.alarms["burst_credit_balance"].threshold == 1099511627776 && local.alarms["burst_credit_balance"].comparison_operator == "LessThanOrEqualToThreshold" && local.alarms["burst_credit_balance"].statistic == "Minimum"
    error_message = "The threshold override applies to burst_credit_balance."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

run "access_points" {
  command = apply

  variables {
    access_points = {
      data = {
        posix_user = { uid = 1000, gid = 1000, secondary_gids = [2000, 2001] }
        root_directory = {
          path          = "/data/app"
          creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" }
        }
      }
      logs = { posix_user = { uid = 1001, gid = 1001 } }
    }
  }

  override_resource {
    target = aws_efs_access_point.this["data"]
    values = {
      id  = "fsap-0000000000000data"
      arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000data"
    }
  }

  override_resource {
    target = aws_efs_access_point.this["logs"]
    values = {
      id  = "fsap-0000000000000logs"
      arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000logs"
    }
  }

  assert {
    condition = (
      aws_efs_access_point.this["data"].file_system_id == "fs-0123456789abcdef0" &&
      aws_efs_access_point.this["data"].posix_user[0].uid == 1000 &&
      aws_efs_access_point.this["data"].posix_user[0].secondary_gids == toset([2000, 2001]) &&
      aws_efs_access_point.this["data"].root_directory[0].path == "/data/app" &&
      aws_efs_access_point.this["data"].root_directory[0].creation_info[0].permissions == "0750" &&
      aws_efs_access_point.this["logs"].posix_user[0].secondary_gids == null
    )
    error_message = "Access points enforce posix_user (secondary gids only when given) and the root directory with creation info."
  }

  assert {
    condition = (
      output.access_point_ids == { data = "fsap-0000000000000data", logs = "fsap-0000000000000logs" } &&
      output.access_point_arns == {
        data = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000data"
        logs = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0000000000000logs"
      }
    )
    error_message = "access_point_ids and access_point_arns are keyed by access point key."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs: identity (V1, V2)
# ---------------------------------------------------------------------------------------------

run "environment_qa_fails" {
  command = plan
  variables {
    environment = "qa"
  }
  expect_failures = [var.environment]
}

run "application_space_fails" {
  command = plan
  variables {
    application = "order service"
  }
  expect_failures = [var.application]
}

run "application_too_long_fails" {
  command = plan
  variables {
    application = format("a%064d", 0)
  }
  expect_failures = [var.application]
}

run "name_space_fails" {
  command = plan
  variables {
    name = "shared files"
  }
  expect_failures = [var.name]
}

run "name_too_long_fails" {
  command = plan
  variables {
    name = format("n%064d", 0)
  }
  expect_failures = [var.name]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: tags (V3)
# ---------------------------------------------------------------------------------------------

run "tags_47_fails" {
  command = plan
  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }
  expect_failures = [var.tags]
}

run "tags_key_upper_aws_prefix_fails" {
  command = plan
  variables {
    tags = { "AWS:owner" = "team" }
  }
  expect_failures = [var.tags]
}

run "tags_key_aws_prefix_fails" {
  command = plan
  variables {
    tags = { "aws:owner" = "team" }
  }
  expect_failures = [var.tags]
}

run "tags_key_too_long_fails" {
  command = plan
  variables {
    tags = { (format("k%0128d", 0)) = "value" }
  }
  expect_failures = [var.tags]
}

run "tags_value_too_long_fails" {
  command = plan
  variables {
    tags = { owner = format("v%0256d", 0) }
  }
  expect_failures = [var.tags]
}

run "tags_value_forbidden_character_fails" {
  command = plan
  variables {
    tags = { owner = "team#1" }
  }
  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: KMS (V4, inline key check, L5)
# ---------------------------------------------------------------------------------------------

run "kms_alias_fails" {
  command = plan
  variables {
    kms_key_arn = "alias/efs"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_aws_managed_alias_fails" {
  command = plan
  variables {
    kms_key_arn = "alias/aws/elasticfilesystem"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_alias_arn_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/efs"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_fails" {
  command = plan
  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_empty_fails" {
  command = plan
  variables {
    kms_key_arn = ""
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_other_partition_pattern_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:gcp:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_aws_managed_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_rsa_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_sign_verify_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_region_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_partition_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws-cn:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: network and HA (V5 to V8, L1 to L4)
# ---------------------------------------------------------------------------------------------

run "subnets_empty_fails" {
  command = plan
  variables {
    network = {
      subnets            = {}
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }
  expect_failures = [var.network]
}

run "subnet_label_invalid_fails" {
  command = plan
  variables {
    network = {
      subnets            = { AZ0 = "subnet-0a1b2c3d4e5f60001", az1 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }
  expect_failures = [var.network]
}

run "subnet_id_invalid_fails" {
  command = plan
  variables {
    network = {
      subnets            = { az0 = "subnet-XYZ", az1 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }
  expect_failures = [var.network]
}

run "security_groups_zero_fails" {
  command = plan
  variables {
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001", az1 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = []
    }
  }
  expect_failures = [var.network]
}

run "security_groups_six_fails" {
  command = plan
  variables {
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001", az1 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60002", "sg-0a1b2c3d4e5f60003", "sg-0a1b2c3d4e5f60004", "sg-0a1b2c3d4e5f60005", "sg-0a1b2c3d4e5f60006"]
    }
  }
  expect_failures = [var.network]
}

run "security_group_id_invalid_fails" {
  command = plan
  variables {
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001", az1 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["default"]
    }
  }
  expect_failures = [var.network]
}

run "subnets_same_az_fails" {
  command = plan
  override_data {
    target = data.aws_subnet.this["az1"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }
  expect_failures = [aws_efs_mount_target.this]
}

run "subnets_two_vpcs_fails" {
  command = plan
  override_data {
    target = data.aws_subnet.this["az1"]
    values = {
      vpc_id            = "vpc-0fedcba9876543210"
      availability_zone = "us-east-1b"
    }
  }
  expect_failures = [aws_efs_mount_target.this]
}

run "security_group_other_vpc_fails" {
  command = plan
  override_data {
    target = data.aws_security_group.this["0"]
    values = {
      vpc_id = "vpc-0fedcba9876543210"
      name   = "orders-dev-shared-efs"
    }
  }
  expect_failures = [aws_efs_mount_target.this]
}

run "security_group_default_fails" {
  command = plan
  override_data {
    target = data.aws_security_group.this["0"]
    values = {
      vpc_id = "vpc-0123456789abcdef0"
      name   = "default"
    }
  }
  expect_failures = [aws_efs_mount_target.this]
}

run "multi_az_one_subnet_fails" {
  command = plan
  variables {
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }
  expect_failures = [var.ha]
}

run "multi_az_with_zone_name_fails" {
  command = plan
  variables {
    ha = { availability_zone_name = "us-east-1a" }
  }
  expect_failures = [var.ha]
}

run "one_zone_two_subnets_fails" {
  command = plan
  variables {
    ha = { multi_az = false, availability_zone_name = "us-east-1a" }
  }
  expect_failures = [var.ha]
}

run "one_zone_without_zone_name_fails" {
  command = plan
  variables {
    ha = { multi_az = false }
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }
  expect_failures = [var.ha]
}

run "one_zone_subnet_in_other_az_fails" {
  command = plan
  variables {
    ha = { multi_az = false, availability_zone_name = "us-east-1c" }
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }
  expect_failures = [aws_efs_mount_target.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: throughput (V9)
# ---------------------------------------------------------------------------------------------

run "throughput_mode_invalid_fails" {
  command = plan
  variables {
    throughput = { mode = "maxIO" }
  }
  expect_failures = [var.throughput]
}

run "provisioned_without_amount_fails" {
  command = plan
  variables {
    throughput = { mode = "provisioned" }
  }
  expect_failures = [var.throughput]
}

run "elastic_with_amount_fails" {
  command = plan
  variables {
    throughput = { provisioned_mibps = 100 }
  }
  expect_failures = [var.throughput]
}

run "provisioned_zero_fails" {
  command = plan
  variables {
    throughput = { mode = "provisioned", provisioned_mibps = 0 }
  }
  expect_failures = [var.throughput]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: lifecycle (V10 to V12)
# ---------------------------------------------------------------------------------------------

run "lifecycle_ia_invalid_fails" {
  command = plan
  variables {
    lifecycle_policy = { transition_to_ia = "AFTER_2_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "lifecycle_archive_invalid_fails" {
  command = plan
  variables {
    lifecycle_policy = { transition_to_archive = "AFTER_2_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "lifecycle_primary_invalid_fails" {
  command = plan
  variables {
    lifecycle_policy = { transition_to_primary_storage_class = "AFTER_7_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "archive_without_ia_fails" {
  command = plan
  variables {
    lifecycle_policy = { transition_to_ia = "NONE", transition_to_archive = "AFTER_90_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "archive_equal_to_ia_fails" {
  command = plan
  variables {
    lifecycle_policy = { transition_to_ia = "AFTER_90_DAYS", transition_to_archive = "AFTER_90_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "archive_before_ia_fails" {
  command = plan
  variables {
    lifecycle_policy = { transition_to_ia = "AFTER_90_DAYS", transition_to_archive = "AFTER_30_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "archive_with_bursting_fails" {
  command = plan
  variables {
    throughput       = { mode = "bursting" }
    lifecycle_policy = { transition_to_archive = "AFTER_90_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "archive_with_provisioned_fails" {
  command = plan
  variables {
    throughput       = { mode = "provisioned", provisioned_mibps = 100 }
    lifecycle_policy = { transition_to_archive = "AFTER_90_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

run "archive_with_one_zone_fails" {
  command = plan
  variables {
    ha = { multi_az = false, availability_zone_name = "us-east-1a" }
    network = {
      subnets            = { az0 = "subnet-0a1b2c3d4e5f60001" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
    lifecycle_policy = { transition_to_archive = "AFTER_90_DAYS" }
  }
  expect_failures = [var.lifecycle_policy]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: access points (V13, V14)
# ---------------------------------------------------------------------------------------------

run "access_point_key_dash_fails" {
  command = plan
  variables {
    access_points = { "app-data" = { posix_user = { uid = 1000, gid = 1000 } } }
  }
  expect_failures = [var.access_points]
}

run "access_point_key_upper_fails" {
  command = plan
  variables {
    access_points = { Data = { posix_user = { uid = 1000, gid = 1000 } } }
  }
  expect_failures = [var.access_points]
}

run "access_point_uid_too_large_fails" {
  command = plan
  variables {
    access_points = { data = { posix_user = { uid = 4294967296, gid = 1000 } } }
  }
  expect_failures = [var.access_points]
}

run "access_point_17_secondary_gids_fails" {
  command = plan
  variables {
    access_points = { data = { posix_user = { uid = 1000, gid = 1000, secondary_gids = range(2000, 2017) } } }
  }
  expect_failures = [var.access_points]
}

run "access_point_path_without_slash_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "data", creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_path_too_long_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = format("/d%099d", 0), creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_path_five_components_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "/a/b/c/d/e", creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_path_dot_component_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "/data/.hidden", creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_path_forbidden_character_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "/data;rm", creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "0750" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_root_without_creation_info_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "/data" }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_permissions_999_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "/data", creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "999" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

run "access_point_permissions_77_fails" {
  command = plan
  variables {
    access_points = {
      data = {
        posix_user     = { uid = 1000, gid = 1000 }
        root_directory = { path = "/data", creation_info = { owner_uid = 1000, owner_gid = 1000, permissions = "77" } }
      }
    }
  }
  expect_failures = [var.access_points]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: clients (V15 to V17, L6)
# ---------------------------------------------------------------------------------------------

run "client_key_invalid_fails" {
  command = plan
  variables {
    client_role_arns = { App = { arn = "arn:aws:iam::111122223333:role/app" } }
  }
  expect_failures = [var.client_role_arns]
}

run "client_user_arn_fails" {
  command = plan
  variables {
    client_role_arns = { app = { arn = "arn:aws:iam::111122223333:user/alice" } }
  }
  expect_failures = [var.client_role_arns]
}

run "client_wrong_partition_fails" {
  command = plan
  variables {
    client_role_arns = { app = { arn = "arn:gcp:iam::111122223333:role/app" } }
  }
  expect_failures = [var.client_role_arns]
}

run "client_duplicate_arn_fails" {
  command = plan
  variables {
    client_role_arns = {
      app      = { arn = "arn:aws:iam::111122223333:role/app" }
      app_copy = { arn = "arn:aws:iam::111122223333:role/app", access = "write" }
    }
  }
  expect_failures = [var.client_role_arns]
}

run "client_access_invalid_fails" {
  command = plan
  variables {
    client_role_arns = { app = { arn = "arn:aws:iam::111122223333:role/app", access = "admin" } }
  }
  expect_failures = [var.client_role_arns]
}

run "client_unknown_access_point_fails" {
  command = plan
  variables {
    access_points    = { data = { posix_user = { uid = 1000, gid = 1000 } } }
    client_role_arns = { app = { arn = "arn:aws:iam::111122223333:role/app", access_point_key = "logs" } }
  }
  expect_failures = [var.client_role_arns]
}

run "client_root_access_point_without_root_fails" {
  command = plan
  variables {
    access_points    = { admin = { posix_user = { uid = 0, gid = 0 } } }
    client_role_arns = { ops = { arn = "arn:aws:iam::111122223333:role/ops", access = "write", access_point_key = "admin" } }
  }
  expect_failures = [var.client_role_arns]
}

# The file system ARN is known at plan here (override_during = plan), so L6 fails at plan in any
# run order.
run "policy_too_long_fails" {
  command = plan
  variables {
    client_role_arns = { for index in range(220) : "client${index}" => { arn = "arn:aws:iam::111122223333:role/${format("r%063d", index)}" } }
  }
  override_resource {
    target          = aws_efs_file_system.this
    override_during = plan
    values = {
      id  = "fs-0123456789abcdef0"
      arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0"
    }
  }
  expect_failures = [aws_efs_file_system_policy.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: alarms (V18)
# ---------------------------------------------------------------------------------------------

run "alarms_unknown_threshold_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", thresholds = { storage_bytes = 1 } }
  }
  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", disabled = ["storage_bytes"] }
  }
  expect_failures = [var.alarms]
}

run "alarms_burst_credit_with_elastic_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", thresholds = { burst_credit_balance = 0 } }
  }
  expect_failures = [var.alarms]
}

run "alarms_sns_topic_invalid_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops-alerts" }
  }
  expect_failures = [var.alarms]
}
