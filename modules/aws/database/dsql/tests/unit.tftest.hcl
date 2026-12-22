# A missing or null kms_key_arn is a hard Terraform error (required, nullable = false) raised before
# any validation runs, so expect_failures cannot catch it and no run tests it.

mock_provider "aws" {
  mock_resource "aws_dsql_cluster" {
    defaults = {
      identifier                = "w4abucpbwuxx6keexyl76lfy12"
      arn                       = "arn:aws:dsql:us-east-1:111122223333:cluster/w4abucpbwuxx6keexyl76lfy12"
      vpc_endpoint_service_name = "com.amazonaws.us-east-1.dsql-fnh4"
      encryption_details = [{
        encryption_status = "ENABLED"
        encryption_type   = "CUSTOMER_MANAGED_KMS_KEY"
      }]
    }
  }

  mock_resource "aws_dsql_cluster_policy" {
    defaults = {
      policy_version = "1"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:core-prod-ledger-mock"
    }
  }

  # Data sources read inside the storage/backup child (the runs that set backup.create = true). The root
  # data sources are set by the override_data blocks below.
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
      name   = "us-east-1"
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

  # Existing vault read by storage/backup when backup.vault = "existing".
  mock_data "aws_backup_vault" {
    defaults = {
      name        = "shared-dsql"
      arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-dsql"
      kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/core-prod-ledger-backup"
    }
  }

  mock_resource "aws_backup_vault" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:core-prod-ledger"
    }
  }

  mock_resource "aws_backup_plan" {
    defaults = {
      arn = "arn:aws:backup:us-east-1:111122223333:backup-plan:0a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d"
    }
  }
}

override_data {
  target = data.aws_caller_identity.current
  values = {
    account_id = "111122223333"
    arn        = "arn:aws:iam::111122223333:role/terraform"
    user_id    = "AROAEXAMPLEID:terraform"
  }
}

override_data {
  target = data.aws_region.current
  values = {
    region      = "us-east-1"
    name        = "us-east-1"
    description = "US East (N. Virginia)"
    endpoint    = "ec2.us-east-1.amazonaws.com"
  }
}

override_data {
  target = data.aws_kms_key.this
  values = {
    arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    key_state      = "Enabled"
    enabled        = true
    key_manager    = "CUSTOMER"
    key_spec       = "SYMMETRIC_DEFAULT"
    key_usage      = "ENCRYPT_DECRYPT"
    aws_account_id = "111122223333"
  }
}

variables {
  application = "core"
  environment = "prod"
  name        = "ledger"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

# ---------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_dsql_cluster.this.deletion_protection_enabled == true && aws_dsql_cluster.this.force_destroy == false
    error_message = "Deletion protection is on and force_destroy is off by default."
  }

  assert {
    condition     = aws_dsql_cluster.this.kms_encryption_key == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && output.kms_key_arn == aws_dsql_cluster.this.kms_encryption_key
    error_message = "The cluster is encrypted with the caller's key ARN (never AWS_OWNED_KMS_KEY) and kms_key_arn echoes it."
  }

  assert {
    condition     = length(aws_dsql_cluster.this.multi_region_properties) == 0 && length(aws_dsql_cluster_peering.this) == 0 && output.peer_cluster_arns == null
    error_message = "Single-Region by default: no multi_region_properties, no peering, peer_cluster_arns null."
  }

  assert {
    condition     = aws_dsql_cluster.this.tags["Name"] == "core-prod-ledger" && aws_dsql_cluster.this.tags["ManagedBy"] == "Terraform" && aws_dsql_cluster.this.tags["Application"] == "core" && aws_dsql_cluster.this.tags["Environment"] == "prod"
    error_message = "The four governance tags are set and Name is <application>-<environment>-<name>."
  }

  assert {
    condition     = length(aws_dsql_cluster_policy.this) == 1 && aws_dsql_cluster_policy.this["this"].identifier == "w4abucpbwuxx6keexyl76lfy12"
    error_message = "The default-deny resource policy is attached to the cluster."
  }

  assert {
    condition = jsondecode(aws_dsql_cluster_policy.this["this"].policy) == {
      Version = "2012-10-17"
      Statement = [{
        Sid       = "DenyConnectOutsideVpc"
        Effect    = "Deny"
        Principal = { AWS = "*" }
        Action    = ["dsql:DbConnect", "dsql:DbConnectAdmin"]
        Resource  = "*"
        Condition = { Null = { "aws:SourceVpc" = "true" } }
      }]
    }
    error_message = "The default policy denies DbConnect and DbConnectAdmin when aws:SourceVpc is null, with Resource \"*\"."
  }

  assert {
    condition     = output.id == "w4abucpbwuxx6keexyl76lfy12" && output.arn == "arn:aws:dsql:us-east-1:111122223333:cluster/w4abucpbwuxx6keexyl76lfy12" && output.name == "core-prod-ledger"
    error_message = "id is the cluster identifier, arn the cluster ARN, name the rendered name."
  }

  assert {
    condition     = output.vpc_endpoint_service_name == "com.amazonaws.us-east-1.dsql-fnh4" && output.encryption_status == "ENABLED"
    error_message = "vpc_endpoint_service_name and encryption_status come from the cluster."
  }

  assert {
    condition     = output.alarm_arns == {} && length(local.alarms) == 0 && length(module.alarms.alarm_names) == 0
    error_message = "Alarms are off by default: the alarm module gets no alarms and alarm_arns is empty."
  }
}

run "key_id_input" {
  command = apply

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = aws_dsql_cluster.this.kms_encryption_key == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && output.kms_key_arn == aws_dsql_cluster.this.kms_encryption_key
    error_message = "A key ID input reaches the cluster as the key ARN read back by the inline key check."
  }
}

run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["total_dpu"]
      thresholds    = { occ_conflicts = 250 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["occ_conflicts", "query_timeouts", "connection_count"])
    error_message = "alarm_arns holds every key except the disabled total_dpu."
  }

  assert {
    condition     = local.alarms["occ_conflicts"].threshold == 250 && local.alarms["query_timeouts"].threshold == 1 && local.alarms["connection_count"].threshold == 8000
    error_message = "thresholds overrides occ_conflicts; the other keys keep their defaults."
  }

  assert {
    condition = alltrue([
      for alarm in values(local.alarms) : alarm.namespace == "AWS/AuroraDSQL" && alarm.dimensions == { ClusterId = "w4abucpbwuxx6keexyl76lfy12" } && alarm.treat_missing_data == "notBreaching"
    ])
    error_message = "Every alarm uses namespace AWS/AuroraDSQL, the ClusterId dimension and treat_missing_data = notBreaching."
  }

  assert {
    condition     = local.alarms["connection_count"].metric_name == "ClusterConnectionCount" && local.alarms["connection_count"].statistic == "Maximum" && local.alarms["occ_conflicts"].metric_name == "OccConflicts" && local.alarms["occ_conflicts"].statistic == "Sum" && local.alarms["occ_conflicts"].period == 300
    error_message = "Metric names, statistics and periods follow the spec table."
  }

  assert {
    condition     = local.alarm_defaults["total_dpu"].period == 3600 && local.alarm_defaults["total_dpu"].threshold == 13699 && local.alarm_defaults["query_timeouts"].comparison_operator == "GreaterThanOrEqualToThreshold"
    error_message = "total_dpu is an hourly Sum above 13699; query_timeouts fires at 1 or more."
  }
}

run "multi_region_one_peer" {
  command = apply

  variables {
    multi_region = {
      witness_region    = "us-west-2"
      peer_cluster_arns = ["arn:aws:dsql:us-east-2:111122223333:cluster/abcde1f234ghijklmnop5qr6st"]
    }
  }

  assert {
    condition     = aws_dsql_cluster.this.multi_region_properties[0].witness_region == "us-west-2"
    error_message = "The cluster is multi-Region with the given witness Region."
  }

  assert {
    condition     = length(aws_dsql_cluster_peering.this) == 1 && aws_dsql_cluster_peering.this["this"].identifier == "w4abucpbwuxx6keexyl76lfy12" && aws_dsql_cluster_peering.this["this"].witness_region == "us-west-2"
    error_message = "One peering resource keyed this, on the cluster, with the witness Region."
  }

  assert {
    condition     = aws_dsql_cluster_peering.this["this"].clusters == toset(["arn:aws:dsql:us-east-2:111122223333:cluster/abcde1f234ghijklmnop5qr6st"]) && output.peer_cluster_arns == toset(["arn:aws:dsql:us-east-2:111122223333:cluster/abcde1f234ghijklmnop5qr6st"])
    error_message = "The peering names the peer cluster and peer_cluster_arns echoes it."
  }
}

run "multi_region_no_peers" {
  command = apply

  variables {
    multi_region = {
      witness_region = "us-west-2"
    }
  }

  assert {
    condition     = aws_dsql_cluster.this.multi_region_properties[0].witness_region == "us-west-2" && length(aws_dsql_cluster_peering.this) == 0 && output.peer_cluster_arns != null && length(output.peer_cluster_arns) == 0
    error_message = "A multi-Region cluster without peers has the witness set, no peering, and an empty peer_cluster_arns."
  }
}

run "vpc_allow_list" {
  command = apply

  variables {
    access = {
      allowed_vpc_ids = ["vpc-0a1b2c3d4e5f60718", "vpc-12345678"]
    }
  }

  assert {
    condition = jsondecode(aws_dsql_cluster_policy.this["this"].policy).Statement[0].Condition == {
      StringNotEquals = { "aws:SourceVpc" = ["vpc-0a1b2c3d4e5f60718", "vpc-12345678"] }
    }
    error_message = "With allowed_vpc_ids the deny uses StringNotEquals on aws:SourceVpc with the sorted VPC list."
  }

  assert {
    condition     = jsondecode(aws_dsql_cluster_policy.this["this"].policy).Statement[0].Resource == "*"
    error_message = "The policy resource is \"*\" (restore safe)."
  }
}

run "public_endpoint_allowed" {
  command = apply

  variables {
    access = {
      public_endpoint_allowed = true
    }
  }

  assert {
    condition     = length(aws_dsql_cluster_policy.this) == 0
    error_message = "public_endpoint_allowed = true attaches no resource policy."
  }
}

run "caller_tags_cannot_override_governance" {
  command = plan

  variables {
    tags = { Name = "other", ManagedBy = "manual", CostCentre = "42" }
  }

  assert {
    condition     = aws_dsql_cluster.this.tags["Name"] == "core-prod-ledger" && aws_dsql_cluster.this.tags["ManagedBy"] == "Terraform" && aws_dsql_cluster.this.tags["CostCentre"] == "42"
    error_message = "Caller tags merge first; governance tags win."
  }
}

# Endpoint (standard 04): <identifier>.dsql.<region>.on.aws from the cluster identifier and the
# provider's Region. Both parts are overridden so the run proves each one is used. Its own state
# (state_key, Terraform 1.11 or later), so the cluster is created with the overridden identifier
# instead of being read from the state of the earlier apply runs.
run "endpoint_from_identifier_and_region" {
  command   = apply
  state_key = "endpoint"

  override_resource {
    target = aws_dsql_cluster.this
    values = {
      identifier = "abcdefghijklmnopqrstuvwxyz"
      arn        = "arn:aws:dsql:eu-west-1:111122223333:cluster/abcdefghijklmnopqrstuvwxyz"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "eu-west-1"
      name   = "eu-west-1"
    }
  }

  assert {
    condition     = output.endpoint == "abcdefghijklmnopqrstuvwxyz.dsql.eu-west-1.on.aws"
    error_message = "endpoint must be <cluster identifier>.dsql.<provider Region>.on.aws."
  }
}

# Backup (standard 03 section 3.2): storage/backup child, vault encrypted with kms_key_arn, the
# cluster selected by ARN.
run "backup_off_by_default" {
  command = plan

  assert {
    condition     = length(module.backup) == 0 && output.backup_plan_arn == null && output.backup_vault_arn == null
    error_message = "Backup is off by default: no storage/backup call, null backup outputs."
  }
}

run "backup_default" {
  command = apply

  variables {
    backup = { create = true }
  }

  assert {
    condition     = length(module.backup) == 1 && local.backup_vault.create && local.backup_vault.arn == null
    error_message = "Backup with create = true creates the vault."
  }

  assert {
    condition     = local.backup_rules.daily.schedule == "cron(0 5 ? * * *)" && local.backup_rules.daily.lifecycle.delete_after == 35 && length(local.backup_rules.daily.copy_actions) == 0
    error_message = "One daily rule at 05:00 UTC keeps recovery points 35 days with no copy."
  }

  assert {
    condition     = keys(local.backup_selections) == ["dsql"] && local.backup_selections.dsql.resources == ["arn:aws:dsql:us-east-1:111122223333:cluster/w4abucpbwuxx6keexyl76lfy12"]
    error_message = "The one selection names this cluster by ARN."
  }

  assert {
    condition     = module.backup[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The backup vault is encrypted with kms_key_arn."
  }

  assert {
    condition     = output.backup_plan_arn == "arn:aws:backup:us-east-1:111122223333:backup-plan:0a1b2c3d-4e5f-6a7b-8c9d-0e1f2a3b4c5d" && output.backup_vault_arn == "arn:aws:backup:us-east-1:111122223333:backup-vault:core-prod-ledger"
    error_message = "backup_plan_arn and backup_vault_arn come from the storage/backup child."
  }
}

run "backup_existing_vault_and_copy" {
  command = plan

  variables {
    backup = {
      create            = true
      vault             = "existing"
      vault_arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-dsql"
      retention_days    = 14
      schedule          = "cron(0 2 ? * * *)"
      copy_to_vault_arn = "arn:aws:backup:us-east-2:111122223333:backup-vault:dr-dsql"
    }
  }

  assert {
    condition     = local.backup_vault == { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-dsql" }
    error_message = "vault = existing passes the vault ARN and creates no vault."
  }

  assert {
    condition     = local.backup_rules.daily.copy_actions == { copy = { destination_vault_arn = "arn:aws:backup:us-east-2:111122223333:backup-vault:dr-dsql", lifecycle = { delete_after = 14 } } } && local.backup_rules.daily.lifecycle.delete_after == 14 && local.backup_rules.daily.schedule == "cron(0 2 ? * * *)"
    error_message = "Retention, schedule and the copy action follow the backup input."
  }

  assert {
    condition     = output.backup_vault_arn == "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-dsql"
    error_message = "backup_vault_arn is the existing vault."
  }
}

# Tag value characters outside [A-Za-z0-9_-] are fine for the cluster when backup is off.
run "backup_off_allows_tag_value_name" {
  command = plan

  variables {
    name   = "ledger.main"
    backup = { create = false }
  }

  assert {
    condition     = aws_dsql_cluster.this.tags["Name"] == "core-prod-ledger.main"
    error_message = "With backup off, name may use any tag value character."
  }
}

run "backup_with_permissions_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundaries/workload"
    backup                   = { create = true }
  }

  assert {
    condition     = length(module.backup) == 1
    error_message = "A valid permissions boundary is accepted and passed to storage/backup."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs: each fails on one rule
# ---------------------------------------------------------------------------------------------

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_application" {
  command = plan

  # backup off, so only the application rule fails (the backup name rule is tested on its own).
  variables {
    application = "core#1"
    backup      = { create = false }
  }

  expect_failures = [var.application]
}

run "bad_name_characters" {
  command = plan

  variables {
    name   = "ledger!"
    backup = { create = false }
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(250) : "l"])
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:CostCentre" = "42" }
  }

  expect_failures = [var.tags]
}

run "key_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/ledger"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_disabled" {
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

run "key_aws_managed" {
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

run "key_asymmetric" {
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

run "key_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_other_account" {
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

run "two_peers_rejected" {
  command = plan

  variables {
    multi_region = {
      witness_region = "us-west-2"
      peer_cluster_arns = [
        "arn:aws:dsql:us-east-2:111122223333:cluster/abcde1f234ghijklmnop5qr6st",
        "arn:aws:dsql:eu-west-1:111122223333:cluster/w4abucpbwuxx6keexyl76lfy12",
      ]
    }
  }

  expect_failures = [var.multi_region]
}

run "peer_arn_malformed" {
  command = plan

  variables {
    multi_region = {
      witness_region    = "us-west-2"
      peer_cluster_arns = ["arn:aws:dsql:us-east-2:111122223333:cluster/short-id"]
    }
  }

  expect_failures = [var.multi_region]
}

run "witness_region_bad_pattern" {
  command = plan

  variables {
    multi_region = {
      witness_region = "US West 2"
    }
  }

  expect_failures = [var.multi_region]
}

run "witness_equals_current_region" {
  command = plan

  variables {
    multi_region = {
      witness_region = "us-east-1"
    }
  }

  expect_failures = [aws_dsql_cluster.this]
}

run "peer_in_current_region" {
  command = plan

  variables {
    multi_region = {
      witness_region    = "us-west-2"
      peer_cluster_arns = ["arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st"]
    }
  }

  expect_failures = [aws_dsql_cluster_peering.this]
}

run "peer_in_witness_region" {
  command = plan

  variables {
    multi_region = {
      witness_region    = "us-west-2"
      peer_cluster_arns = ["arn:aws:dsql:us-west-2:111122223333:cluster/abcde1f234ghijklmnop5qr6st"]
    }
  }

  expect_failures = [aws_dsql_cluster_peering.this]
}

run "vpc_id_malformed" {
  command = plan

  variables {
    access = {
      allowed_vpc_ids = ["vpc-XYZ"]
    }
  }

  expect_failures = [var.access]
}

run "public_endpoint_with_allow_list" {
  command = plan

  variables {
    access = {
      public_endpoint_allowed = true
      allowed_vpc_ids         = ["vpc-0a1b2c3d4e5f60718"]
    }
  }

  expect_failures = [var.access]
}

run "unknown_alarm_key" {
  command = plan

  variables {
    alarms = {
      thresholds = { commit_latency = 10 }
    }
  }

  expect_failures = [var.alarms]
}

run "alarm_topic_malformed" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "ops-alerts"
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_without_topic_warn" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarm_notifications]
}

run "backup_rejects_existing_without_arn" {
  command = plan

  variables {
    backup = { vault = "existing" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_create_with_arn" {
  command = plan

  variables {
    backup = { vault_arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-dsql" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_unknown_vault_mode" {
  command = plan

  variables {
    backup = { vault = "shared", vault_arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-dsql" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_rate_schedule" {
  command = plan

  variables {
    backup = { schedule = "rate(1 day)" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_zero_retention" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_fractional_retention" {
  command = plan

  variables {
    backup = { retention_days = 1.5 }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_bad_copy_vault_arn" {
  command = plan

  variables {
    backup = { copy_to_vault_arn = "arn:aws:s3:::dr-bucket" }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_bad_existing_vault_arn" {
  command = plan

  variables {
    backup = { vault = "existing", vault_arn = "arn:aws:backup:us-east-1:111122223333:backup-plan:shared-dsql" }
  }

  expect_failures = [var.backup]
}

# The vault and plan are named <application>-<environment>-<name>; AWS Backup names accept only
# [A-Za-z0-9_-]. A tag-value character such as . is rejected while backup is on. Each value passes
# the application and name tag-value rules, so only the backup name rule fails.
run "backup_rejects_name_outside_backup_charset" {
  command = plan

  variables {
    name   = "ledger.main"
    backup = { create = true }
  }

  expect_failures = [var.backup]
}

run "backup_rejects_application_outside_backup_charset" {
  command = plan

  variables {
    application = "core app"
    backup      = { create = true }
  }

  expect_failures = [var.backup]
}

run "bad_permissions_boundary_arn" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}
