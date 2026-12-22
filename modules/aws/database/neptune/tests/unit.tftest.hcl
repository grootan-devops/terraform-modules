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

  mock_data "aws_neptune_engine_version" {
    defaults = {
      version_actual                     = "1.4.5.0"
      parameter_group_family             = "neptune1.4"
      exportable_log_types               = ["audit", "slowquery"]
      supports_log_exports_to_cloudwatch = true
    }
  }

  mock_data "aws_neptune_orderable_db_instance" {
    defaults = {
      supports_iam_database_authentication = true
      supports_storage_encryption          = true
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      availability_zone = "us-east-1a"
      vpc_id            = "vpc-0123456789abcdef0"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      name   = "social-dev-graph-clients"
      vpc_id = "vpc-0123456789abcdef0"
    }
  }

  mock_resource "aws_neptune_cluster" {
    defaults = {
      arn                 = "arn:aws:rds:us-east-1:111122223333:cluster:social-dev-graph"
      endpoint            = "social-dev-graph.cluster-abcdefghijkl.us-east-1.neptune.amazonaws.com"
      reader_endpoint     = "social-dev-graph.cluster-ro-abcdefghijkl.us-east-1.neptune.amazonaws.com"
      cluster_resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    }
  }

  mock_resource "aws_neptune_cluster_instance" {
    defaults = {
      arn = "arn:aws:rds:us-east-1:111122223333:db:social-dev-graph-i1"
    }
  }

  mock_resource "aws_neptune_subnet_group" {
    defaults = {
      arn = "arn:aws:rds:us-east-1:111122223333:subgrp:social-dev-graph"
    }
  }

  mock_resource "aws_neptune_cluster_parameter_group" {
    defaults = {
      arn = "arn:aws:rds:us-east-1:111122223333:cluster-pg:social-dev-graph-neptune1-4"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/neptune/social-dev-graph/audit"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:social-dev-graph-mock"
    }
  }
}

# Subnet b sits in a second AZ; every run that keeps the default network sees two AZs.
override_data {
  target = data.aws_subnet.this["b"]
  values = {
    availability_zone = "us-east-1b"
    vpc_id            = "vpc-0123456789abcdef0"
  }
}

variables {
  application = "social"
  environment = "dev"
  name        = "graph"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network = {
    subnets = {
      a = "subnet-0aaaaaaaaaaaaaaa1"
      b = "subnet-0bbbbbbbbbbbbbbb2"
    }
    security_group_ids = ["sg-0123456789abcdef1"]
  }
  database = {
    engine_version = "1.4.5.0"
  }
}

# ---------------------------------------------------------------------------------------------
# Happy paths
# ---------------------------------------------------------------------------------------------

run "kms_key_empty_rejected" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_in_other_region" {
  command = plan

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

  variables {
    logging = { exports = [] }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "minimal_defaults" {
  command = apply

  assert {
    condition     = aws_neptune_cluster.this.cluster_identifier == "social-dev-graph" && aws_neptune_cluster.this.engine == "neptune" && aws_neptune_cluster.this.engine_version == "1.4.5.0" && aws_neptune_cluster.this.port == 8182
    error_message = "The cluster is Neptune 1.4.5.0 on port 8182, named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_neptune_cluster.this.storage_encrypted && aws_neptune_cluster.this.kms_key_arn == var.kms_key_arn && aws_neptune_cluster.this.storage_type == "standard"
    error_message = "Storage is encrypted with the caller's key on standard storage."
  }

  assert {
    condition     = length(aws_neptune_cluster.this.serverless_v2_scaling_configuration) == 1 && aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 1 && aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].max_capacity == 16
    error_message = "Neptune Serverless scales from 1 to 16 NCUs by default."
  }

  assert {
    condition     = keys(aws_neptune_cluster_instance.this) == ["i1", "i2"] && alltrue([for instance in aws_neptune_cluster_instance.this : instance.instance_class == "db.serverless" && instance.publicly_accessible == false && instance.engine == "neptune"])
    error_message = "One writer and one reader, both db.serverless and private."
  }

  assert {
    condition     = aws_neptune_cluster_instance.this["i1"].identifier == "social-dev-graph-i1" && aws_neptune_cluster_instance.this["i1"].promotion_tier == 0 && aws_neptune_cluster_instance.this["i2"].identifier == "social-dev-graph-i2" && aws_neptune_cluster_instance.this["i2"].promotion_tier == 1
    error_message = "Instances are named <rendered_name>-<key>; the writer has tier 0, readers ha.reader_promotion_tier."
  }

  assert {
    condition     = aws_neptune_cluster_instance.this["i1"].availability_zone == "us-east-1a" && aws_neptune_cluster_instance.this["i2"].availability_zone == "us-east-1b"
    error_message = "Writer and reader are placed in different AZs."
  }

  assert {
    condition     = alltrue([for instance in aws_neptune_cluster_instance.this : instance.auto_minor_version_upgrade == true && instance.apply_immediately == false && instance.neptune_subnet_group_name == "social-dev-graph"])
    error_message = "Instances take minor upgrades in the window, defer changes and use the module subnet group."
  }

  assert {
    condition     = aws_neptune_cluster.this.deletion_protection == true && aws_neptune_cluster.this.skip_final_snapshot == false && aws_neptune_cluster.this.final_snapshot_identifier == "social-dev-graph-final"
    error_message = "Deletion protection is on and a final snapshot <cluster_identifier>-final is taken."
  }

  assert {
    condition     = aws_neptune_cluster.this.backup_retention_period == 7 && aws_neptune_cluster.this.copy_tags_to_snapshot == true
    error_message = "Native backups keep 7 days and copy tags to snapshots."
  }

  assert {
    condition     = aws_neptune_cluster.this.allow_major_version_upgrade == false && aws_neptune_cluster.this.apply_immediately == false
    error_message = "Major upgrades are blocked and changes wait for the maintenance window by default."
  }

  assert {
    condition     = aws_neptune_cluster.this.iam_database_authentication_enabled == true && length(aws_neptune_cluster.this.iam_roles) == 0 && aws_neptune_cluster.this.global_cluster_identifier == null && aws_neptune_cluster.this.replication_source_identifier == null && aws_neptune_cluster.this.snapshot_identifier == null
    error_message = "IAM auth is on; no associated roles, global cluster, replication source or snapshot restore."
  }

  assert {
    condition     = toset(aws_neptune_cluster.this.vpc_security_group_ids) == toset(["sg-0123456789abcdef1"]) && aws_neptune_cluster.this.neptune_subnet_group_name == "social-dev-graph"
    error_message = "The cluster uses the caller's security groups and the module subnet group."
  }

  assert {
    condition     = aws_neptune_subnet_group.this.name == "social-dev-graph" && toset(aws_neptune_subnet_group.this.subnet_ids) == toset(["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"])
    error_message = "The subnet group is named after the cluster and holds the caller's subnets."
  }

  assert {
    condition     = aws_neptune_cluster_parameter_group.this.family == "neptune1.4" && aws_neptune_cluster_parameter_group.this.name == "social-dev-graph-neptune1-4" && aws_neptune_cluster.this.neptune_cluster_parameter_group_name == "social-dev-graph-neptune1-4"
    error_message = "The cluster parameter group uses the engine's family and is named <cluster_identifier>-<family>."
  }

  assert {
    condition = (
      length(aws_neptune_cluster_parameter_group.this.parameter) == 2
      && contains([for parameter in aws_neptune_cluster_parameter_group.this.parameter : "${parameter.name}=${parameter.value}=${parameter.apply_method}"], "neptune_enable_audit_log=1=pending-reboot")
      && contains([for parameter in aws_neptune_cluster_parameter_group.this.parameter : "${parameter.name}=${parameter.value}=${parameter.apply_method}"], "neptune_enable_slow_query_log=disabled=immediate")
    )
    error_message = "Audit logging is on (static, pending-reboot); slow-query logging is disabled when slowquery is not exported."
  }

  assert {
    condition     = toset(aws_neptune_cluster.this.enable_cloudwatch_logs_exports) == toset(["audit"]) && keys(module.log_group) == ["audit"]
    error_message = "Only audit is exported by default, with one module log group."
  }

  assert {
    condition     = module.log_group["audit"].name == "/aws/neptune/social-dev-graph/audit" && module.log_group["audit"].kms_key_arn == var.kms_key_arn
    error_message = "The audit log group is /aws/neptune/<cluster_identifier>/audit, encrypted with the caller's key."
  }

  assert {
    condition     = aws_neptune_cluster.this.tags == tomap({ Application = "social", Environment = "dev", Name = "social-dev-graph", ManagedBy = "Terraform" }) && aws_neptune_cluster_instance.this["i2"].tags["Name"] == "social-dev-graph-i2"
    error_message = "Governance tags are applied; instances override only Name."
  }

  assert {
    condition     = output.id == "social-dev-graph" && output.name == "social-dev-graph" && output.kms_key_arn == var.kms_key_arn && output.port == 8182
    error_message = "Baseline outputs echo the identifier, rendered name, key and port."
  }

  assert {
    condition     = output.endpoint == "social-dev-graph.cluster-abcdefghijkl.us-east-1.neptune.amazonaws.com" && output.reader_endpoint == "social-dev-graph.cluster-ro-abcdefghijkl.us-east-1.neptune.amazonaws.com" && output.cluster_resource_id == "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    error_message = "Endpoints and the cluster resource ID are exported."
  }

  assert {
    condition     = output.instance_ids == { i1 = "social-dev-graph-i1", i2 = "social-dev-graph-i2" } && output.db_subnet_group_name == "social-dev-graph" && output.parameter_group_name == "social-dev-graph-neptune1-4"
    error_message = "Instance, subnet group and parameter group names are exported."
  }

  assert {
    condition     = keys(output.log_group_arns) == ["audit"] && output.alarm_arns == {} && length(module.alarms) == 0
    error_message = "One log group ARN; alarms are off by default."
  }

  assert {
    condition = (
      jsondecode(output.consumer_policy_json.read).Statement[0].Resource == "arn:aws:neptune-db:us-east-1:111122223333:cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ/*"
      && toset(jsondecode(output.consumer_policy_json.read).Statement[0].Action) == toset(["neptune-db:ReadDataViaQuery", "neptune-db:GetQueryStatus", "neptune-db:GetEngineStatus", "neptune-db:GetGraphSummary"])
      && toset(jsondecode(output.consumer_policy_json.write).Statement[0].Action) == toset(["neptune-db:ReadDataViaQuery", "neptune-db:GetQueryStatus", "neptune-db:GetEngineStatus", "neptune-db:GetGraphSummary", "neptune-db:WriteDataViaQuery", "neptune-db:DeleteDataViaQuery"])
      && jsondecode(output.consumer_policy_json.write).Version == "2012-10-17"
    )
    error_message = "consumer_policy_json holds read and write policies on the cluster resource ID path."
  }
}

run "provisioned" {
  command = plan

  variables {
    capacity = { instance_class = "db.r6g.large" }
  }

  assert {
    condition     = length(aws_neptune_cluster.this.serverless_v2_scaling_configuration) == 0 && alltrue([for instance in aws_neptune_cluster_instance.this : instance.instance_class == "db.r6g.large"])
    error_message = "A provisioned class sets no serverless scaling and is used by every instance."
  }

  assert {
    condition     = length(data.aws_neptune_orderable_db_instance.this) == 1 && data.aws_neptune_orderable_db_instance.this[0].instance_class == "db.r6g.large" && data.aws_neptune_orderable_db_instance.this[0].engine_version == "1.4.5.0"
    error_message = "The orderable lookup checks the provisioned class on the engine version."
  }
}

run "serverless_skips_orderable_lookup" {
  command = plan

  variables {
    capacity = { serverless = { min_capacity = 2.5, max_capacity = 64 } }
  }

  assert {
    condition     = length(data.aws_neptune_orderable_db_instance.this) == 0 && aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 2.5 && aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].max_capacity == 64
    error_message = "db.serverless uses the caller's range and skips the orderable lookup."
  }
}

run "audit_and_slowquery" {
  command = apply

  variables {
    logging    = { exports = ["audit", "slowquery"], retention_in_days = 365 }
    parameters = { neptune_slow_query_log_threshold = "2000", neptune_query_timeout = "60000" }
  }

  assert {
    condition     = toset(aws_neptune_cluster.this.enable_cloudwatch_logs_exports) == toset(["audit", "slowquery"]) && toset(keys(module.log_group)) == toset(["audit", "slowquery"])
    error_message = "Both types are exported, each with a module log group."
  }

  assert {
    condition     = module.log_group["slowquery"].name == "/aws/neptune/social-dev-graph/slowquery" && module.log_group["slowquery"].kms_key_arn == var.kms_key_arn
    error_message = "The slowquery log group is named by AWS's pattern and encrypted with the caller's key."
  }

  assert {
    condition = (
      length(aws_neptune_cluster_parameter_group.this.parameter) == 4
      && contains([for parameter in aws_neptune_cluster_parameter_group.this.parameter : "${parameter.name}=${parameter.value}=${parameter.apply_method}"], "neptune_enable_slow_query_log=info=immediate")
      && contains([for parameter in aws_neptune_cluster_parameter_group.this.parameter : "${parameter.name}=${parameter.value}=${parameter.apply_method}"], "neptune_slow_query_log_threshold=2000=immediate")
      && contains([for parameter in aws_neptune_cluster_parameter_group.this.parameter : "${parameter.name}=${parameter.value}=${parameter.apply_method}"], "neptune_query_timeout=60000=pending-reboot")
      && contains([for parameter in aws_neptune_cluster_parameter_group.this.parameter : "${parameter.name}=${parameter.value}=${parameter.apply_method}"], "neptune_enable_audit_log=1=pending-reboot")
    )
    error_message = "slowquery sets neptune_enable_slow_query_log = info; caller parameters use their apply method (dynamic immediate, static pending-reboot)."
  }

  assert {
    condition     = toset(keys(output.log_group_arns)) == toset(["audit", "slowquery"])
    error_message = "log_group_arns lists both types."
  }
}

run "no_exports" {
  command = plan

  variables {
    logging = { exports = [] }
  }

  assert {
    condition     = length(aws_neptune_cluster.this.enable_cloudwatch_logs_exports) == 0 && length(module.log_group) == 0 && output.log_group_arns == {}
    error_message = "logging.exports = [] exports nothing and creates no log group."
  }
}

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:social-dev-alerts"
      thresholds    = { cpu_utilization = 70, ncu_utilization = 95 }
    }
  }

  assert {
    condition     = length(module.alarms) == 1 && toset(keys(output.alarm_arns)) == toset(["cpu_utilization", "freeable_memory", "volume_bytes_left", "replica_lag", "ncu_utilization", "main_request_queue"])
    error_message = "All six alarms apply to a serverless cluster with a reader."
  }

  assert {
    condition     = local.alarms["cpu_utilization"].threshold == 70 && local.alarms["ncu_utilization"].threshold == 95 && local.alarms["replica_lag"].threshold == 1000 && local.alarms["volume_bytes_left"].threshold == 10995116277760 && local.alarms["main_request_queue"].threshold == 100 && local.alarms["freeable_memory"].threshold == 268435456
    error_message = "Thresholds override defaults by key; defaults are 1000 ms, 10 TiB, 100 requests and 256 MiB."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/Neptune" && alarm.evaluation_periods == 3 && alarm.period == 300 && alarm.treat_missing_data == "notBreaching" && alarm.dimensions["DBClusterIdentifier"] == "social-dev-graph"])
    error_message = "Alarms use AWS/Neptune, 3 x 300 s, notBreaching and the cluster dimension."
  }

  assert {
    condition     = local.alarms["cpu_utilization"].dimensions["Role"] == "WRITER" && local.alarms["freeable_memory"].dimensions["Role"] == "WRITER" && length(local.alarms["replica_lag"].dimensions) == 1 && length(local.alarms["main_request_queue"].dimensions) == 1
    error_message = "CPU and memory alarm on the writer role; the others on the cluster only."
  }

  assert {
    condition     = local.alarms["main_request_queue"].statistic == "Sum" && local.alarms["volume_bytes_left"].statistic == "Minimum" && local.alarms["ncu_utilization"].statistic == "Maximum" && local.alarms["cpu_utilization"].statistic == "Average"
    error_message = "Statistics follow the spec."
  }
}

run "alarms_provisioned_single_writer" {
  command = plan

  variables {
    capacity = { instance_class = "db.r6g.large" }
    ha       = { multi_az = false, reader_count = 0 }
    alarms   = { create = true, disabled = ["main_request_queue"] }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["cpu_utilization", "freeable_memory", "volume_bytes_left"]) && keys(aws_neptune_cluster_instance.this) == ["i1"]
    error_message = "Provisioned single-writer clusters get no ncu_utilization or replica_lag alarm; disabled keys are skipped."
  }
}

run "long_name_truncation" {
  command = plan

  variables {
    name = "relationship-graph-for-the-recommendation-engine-team"
  }

  assert {
    condition     = aws_neptune_cluster.this.cluster_identifier == "social-dev-relationship-graph-for-the-recommendation-engi-5717f" && aws_neptune_cluster_instance.this["i1"].identifier == "social-dev-relationship-graph-for-the-recommendation-e-5717f-i1"
    error_message = "Identifiers above 63 characters keep a prefix and a 5-character hash."
  }

  assert {
    condition     = length(aws_neptune_cluster.this.cluster_identifier) == 63 && alltrue([for instance in aws_neptune_cluster_instance.this : length(instance.identifier) <= 63 && !strcontains(instance.identifier, "--")])
    error_message = "Every identifier is at most 63 characters with no double hyphen."
  }

  assert {
    condition     = aws_neptune_cluster.this.final_snapshot_identifier == "social-dev-relationship-graph-for-the-recommendation-engi-5717f-final" && aws_neptune_subnet_group.this.name == aws_neptune_cluster.this.cluster_identifier
    error_message = "The final snapshot and subnet group follow the truncated identifier."
  }
}

run "iam_auth_off" {
  command = apply

  variables {
    access = { iam_database_authentication = false }
  }

  assert {
    condition     = aws_neptune_cluster.this.iam_database_authentication_enabled == false && output.consumer_policy_json == null
    error_message = "With IAM auth off there is no consumer policy."
  }
}

run "associated_roles_and_options" {
  command = plan

  variables {
    associated_roles = { bulk_loader = "arn:aws:iam::111122223333:role/social-dev-graph-loader" }
    database         = { engine_version = "1.4.5.0", port = 8200 }
    ha               = { reader_count = 3, reader_promotion_tier = 2 }
    backup           = { retention_days = 35, preferred_window = "02:00-03:00", skip_final_snapshot = true, copy_tags_to_snapshot = false }
    maintenance      = { preferred_window = "sun:04:00-sun:05:00", auto_minor_version_upgrade = false, allow_major_version_upgrade = true, apply_immediately = true }
    protection       = { deletion_protection = false }
    tags             = { Team = "graph", ManagedBy = "someone" }
  }

  assert {
    condition     = toset(aws_neptune_cluster.this.iam_roles) == toset(["arn:aws:iam::111122223333:role/social-dev-graph-loader"]) && aws_neptune_cluster.this.port == 8200
    error_message = "Associated roles and the port are passed through."
  }

  assert {
    condition     = keys(aws_neptune_cluster_instance.this) == ["i1", "i2", "i3", "i4"] && aws_neptune_cluster_instance.this["i3"].availability_zone == "us-east-1a" && aws_neptune_cluster_instance.this["i4"].promotion_tier == 2
    error_message = "Readers i2..i4 round-robin over the AZs with the reader promotion tier."
  }

  assert {
    condition     = aws_neptune_cluster.this.backup_retention_period == 35 && aws_neptune_cluster.this.preferred_backup_window == "02:00-03:00" && aws_neptune_cluster.this.skip_final_snapshot && aws_neptune_cluster.this.final_snapshot_identifier == null && aws_neptune_cluster.this.copy_tags_to_snapshot == false
    error_message = "Backup settings pass through; skipping the final snapshot sets no identifier."
  }

  assert {
    condition     = aws_neptune_cluster.this.preferred_maintenance_window == "sun:04:00-sun:05:00" && aws_neptune_cluster.this.allow_major_version_upgrade && aws_neptune_cluster.this.apply_immediately && alltrue([for instance in aws_neptune_cluster_instance.this : !instance.auto_minor_version_upgrade && instance.preferred_maintenance_window == "sun:04:00-sun:05:00"])
    error_message = "Maintenance settings reach the cluster and instances."
  }

  assert {
    condition     = aws_neptune_cluster.this.deletion_protection == false && aws_neptune_cluster.this.tags["Team"] == "graph" && aws_neptune_cluster.this.tags["ManagedBy"] == "Terraform"
    error_message = "Caller tags merge under governance tags, which win."
  }
}

run "family_fallback_when_lookup_is_empty" {
  command = plan

  variables {
    capacity = { instance_class = "db.r5.large" }
    database = { engine_version = "1.1.1.0" }
  }

  override_data {
    target = data.aws_neptune_engine_version.this
    values = {
      version_actual                     = "1.1.1.0"
      parameter_group_family             = ""
      exportable_log_types               = ["audit", "slowquery"]
      supports_log_exports_to_cloudwatch = true
    }
  }

  assert {
    condition     = aws_neptune_cluster_parameter_group.this.family == "neptune1" && aws_neptune_cluster_parameter_group.this.name == "social-dev-graph-neptune1"
    error_message = "Engines before 1.2.0.0 fall back to the neptune1 family."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs: input validations (one rule each)
# ---------------------------------------------------------------------------------------------

run "rejects_bad_environment" {
  command = plan
  variables {
    environment = "test"
  }
  expect_failures = [var.environment]
}

run "rejects_bad_application" {
  command = plan
  variables {
    application = "Social"
  }
  expect_failures = [var.application]
}

run "rejects_bad_name" {
  command = plan
  variables {
    name = "graph-"
  }
  expect_failures = [var.name]
}

run "rejects_long_rendered_name" {
  command = plan
  variables {
    name = "a${join("", [for index in range(230) : "b"])}"
  }
  expect_failures = [var.name]
}

run "rejects_tags_managedby_case_variant" {
  command = plan
  variables {
    tags = { managedBy = "someone" }
  }
  expect_failures = [var.tags]
}

run "rejects_tags_aws_prefix" {
  command = plan
  variables {
    tags = { "aws:team" = "graph" }
  }
  expect_failures = [var.tags]
}

run "rejects_too_many_tags" {
  command = plan
  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }
  expect_failures = [var.tags]
}

run "rejects_tags_bad_characters" {
  command = plan
  variables {
    tags = { "team*" = "graph" }
  }
  expect_failures = [var.tags]
}

run "rejects_tags_duplicate_ignoring_case" {
  command = plan
  variables {
    tags = { Team = "graph", team = "graph" }
  }
  expect_failures = [var.tags]
}

run "rejects_kms_alias" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/social-dev-graph"
  }
  expect_failures = [var.kms_key_arn]
}

run "rejects_kms_key_id" {
  command = plan
  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

run "rejects_malformed_kms_arn" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/not-a-key"
  }
  expect_failures = [var.kms_key_arn]
}

run "rejects_single_subnet" {
  command = plan
  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }
  expect_failures = [var.network]
}

run "rejects_bad_subnet_label" {
  command = plan
  variables {
    network = {
      subnets            = { A = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }
  expect_failures = [var.network]
}

run "rejects_bad_subnet_id" {
  command = plan
  variables {
    network = {
      subnets            = { a = "subnet-xyz", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }
  expect_failures = [var.network]
}

run "rejects_duplicate_subnet" {
  command = plan
  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0aaaaaaaaaaaaaaa1" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }
  expect_failures = [var.network]
}

run "rejects_no_security_group" {
  command = plan
  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = []
    }
  }
  expect_failures = [var.network]
}

run "rejects_bad_security_group_id" {
  command = plan
  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["group-1"]
    }
  }
  expect_failures = [var.network]
}

run "rejects_duplicate_security_group" {
  command = plan
  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["sg-0123456789abcdef1", "sg-0123456789abcdef1"]
    }
  }
  expect_failures = [var.network]
}

run "rejects_bad_engine_version" {
  command = plan
  variables {
    database = { engine_version = "1.4" }
  }
  expect_failures = [var.database]
}

run "rejects_bad_port" {
  command = plan
  variables {
    database = { engine_version = "1.4.5.0", port = 80 }
  }
  expect_failures = [var.database]
}

run "rejects_bad_instance_class" {
  command = plan
  variables {
    capacity = { instance_class = "r6g.large" }
  }
  expect_failures = [var.capacity]
}

run "rejects_serverless_with_provisioned_class" {
  command = plan
  variables {
    capacity = { instance_class = "db.r6g.large", serverless = { min_capacity = 1, max_capacity = 16 } }
  }
  expect_failures = [var.capacity]
}

run "rejects_serverless_on_engine_1_1" {
  command = plan
  variables {
    database = { engine_version = "1.1.1.0" }
  }
  expect_failures = [var.capacity]
}

run "rejects_min_capacity_below_1" {
  command = plan
  variables {
    capacity = { serverless = { min_capacity = 0.5, max_capacity = 16 } }
  }
  expect_failures = [var.capacity]
}

run "rejects_max_capacity_above_128" {
  command = plan
  variables {
    capacity = { serverless = { min_capacity = 1, max_capacity = 129 } }
  }
  expect_failures = [var.capacity]
}

run "rejects_max_capacity_below_2_5" {
  command = plan
  variables {
    capacity = { serverless = { min_capacity = 1, max_capacity = 2 } }
  }
  expect_failures = [var.capacity]
}

run "rejects_min_capacity_above_max" {
  command = plan
  variables {
    capacity = { serverless = { min_capacity = 32, max_capacity = 16 } }
  }
  expect_failures = [var.capacity]
}

run "rejects_multi_az_without_readers" {
  command = plan
  variables {
    ha = { multi_az = true, reader_count = 0 }
  }
  expect_failures = [var.ha]
}

run "rejects_single_az_with_readers" {
  command = plan
  variables {
    ha = { multi_az = false, reader_count = 1 }
  }
  expect_failures = [var.ha]
}

run "rejects_reader_count_16" {
  command = plan
  variables {
    ha = { reader_count = 16 }
  }
  expect_failures = [var.ha]
}

run "rejects_bad_promotion_tier" {
  command = plan
  variables {
    ha = { reader_promotion_tier = 16 }
  }
  expect_failures = [var.ha]
}

run "rejects_retention_0" {
  command = plan
  variables {
    backup = { retention_days = 0 }
  }
  expect_failures = [var.backup]
}

run "rejects_retention_36" {
  command = plan
  variables {
    backup = { retention_days = 36 }
  }
  expect_failures = [var.backup]
}

run "rejects_bad_backup_window_format" {
  command = plan
  variables {
    backup = { preferred_window = "3:00-04:00" }
  }
  expect_failures = [var.backup]
}

run "rejects_short_backup_window" {
  command = plan
  variables {
    backup = { preferred_window = "03:00-03:15" }
  }
  expect_failures = [var.backup]
}

run "rejects_bad_maintenance_window_format" {
  command = plan
  variables {
    maintenance = { preferred_window = "Sun:04:00-Sun:05:00" }
  }
  expect_failures = [var.maintenance]
}

run "rejects_short_maintenance_window" {
  command = plan
  variables {
    maintenance = { preferred_window = "sun:04:00-sun:04:10" }
  }
  expect_failures = [var.maintenance]
}

run "rejects_bad_associated_role" {
  command = plan
  variables {
    associated_roles = { bulk_loader = "arn:aws:iam::111122223333:user/loader" }
  }
  expect_failures = [var.associated_roles]
}

run "rejects_duplicate_associated_role" {
  command = plan
  variables {
    associated_roles = {
      loader_a = "arn:aws:iam::111122223333:role/social-dev-graph-loader"
      loader_b = "arn:aws:iam::111122223333:role/social-dev-graph-loader"
    }
  }
  expect_failures = [var.associated_roles]
}

run "rejects_general_export" {
  command = plan
  variables {
    logging = { exports = ["general"] }
  }
  expect_failures = [var.logging]
}

run "rejects_bad_log_retention" {
  command = plan
  variables {
    logging = { retention_in_days = 10 }
  }
  expect_failures = [var.logging]
}

run "rejects_unknown_parameter" {
  command = plan
  variables {
    parameters = { neptune_lab_mode = "1" }
  }
  expect_failures = [var.parameters]
}

run "rejects_bad_parameter_value" {
  command = plan
  variables {
    parameters = { neptune_query_timeout = "5" }
  }
  expect_failures = [var.parameters]
}

run "rejects_bad_sns_topic_arn" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "social-dev-alerts" }
  }
  expect_failures = [var.alarms]
}

run "rejects_unknown_alarm_key" {
  command = plan
  variables {
    alarms = { create = true, thresholds = { buffer_cache_hit_ratio = 90 } }
  }
  expect_failures = [var.alarms]
}

run "rejects_negative_alarm_threshold" {
  command = plan
  variables {
    alarms = { create = true, thresholds = { cpu_utilization = -1 } }
  }
  expect_failures = [var.alarms]
}

run "rejects_ncu_alarm_with_provisioned_class" {
  command = plan
  variables {
    capacity = { instance_class = "db.r6g.large" }
    alarms   = { create = true, thresholds = { ncu_utilization = 80 } }
  }
  expect_failures = [var.alarms]
}

run "rejects_replica_lag_alarm_without_readers" {
  command = plan
  variables {
    ha     = { multi_az = false, reader_count = 0 }
    alarms = { create = true, disabled = ["replica_lag"] }
  }
  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: inline key check postconditions
# ---------------------------------------------------------------------------------------------

run "rejects_disabled_key" {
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

run "rejects_aws_managed_key" {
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

run "rejects_wrong_key_spec" {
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

run "rejects_wrong_key_usage" {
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

run "rejects_key_in_other_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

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

# ---------------------------------------------------------------------------------------------
# Negative runs: late network, engine and class checks
# ---------------------------------------------------------------------------------------------

run "rejects_subnets_in_one_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["b"]
    values = {
      availability_zone = "us-east-1a"
      vpc_id            = "vpc-0123456789abcdef0"
    }
  }

  expect_failures = [aws_neptune_subnet_group.this]
}

run "rejects_subnets_in_two_vpcs" {
  command = plan

  override_data {
    target = data.aws_subnet.this["b"]
    values = {
      availability_zone = "us-east-1b"
      vpc_id            = "vpc-0fedcba9876543210"
    }
  }

  expect_failures = [aws_neptune_subnet_group.this]
}

run "rejects_security_group_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_security_group.this["0"]
    values = {
      name   = "other-clients"
      vpc_id = "vpc-0fedcba9876543210"
    }
  }

  expect_failures = [data.aws_security_group.this]
}

run "rejects_engine_without_log_exports" {
  command = plan

  override_data {
    target = data.aws_neptune_engine_version.this
    values = {
      version_actual                     = "1.4.5.0"
      parameter_group_family             = "neptune1.4"
      exportable_log_types               = ["audit", "slowquery"]
      supports_log_exports_to_cloudwatch = false
    }
  }

  expect_failures = [data.aws_neptune_engine_version.this]
}

run "rejects_export_type_not_exportable" {
  command = plan

  variables {
    logging = { exports = ["audit", "slowquery"] }
  }

  override_data {
    target = data.aws_neptune_engine_version.this
    values = {
      version_actual                     = "1.4.5.0"
      parameter_group_family             = "neptune1.4"
      exportable_log_types               = ["audit"]
      supports_log_exports_to_cloudwatch = true
    }
  }

  expect_failures = [data.aws_neptune_engine_version.this]
}

run "rejects_class_without_iam_auth" {
  command = plan

  variables {
    capacity = { instance_class = "db.t3.medium" }
  }

  override_data {
    target = data.aws_neptune_orderable_db_instance.this[0]
    values = {
      supports_iam_database_authentication = false
      supports_storage_encryption          = true
    }
  }

  expect_failures = [data.aws_neptune_orderable_db_instance.this]
}

run "rejects_class_without_storage_encryption" {
  command = plan

  variables {
    capacity = { instance_class = "db.t3.medium" }
  }

  override_data {
    target = data.aws_neptune_orderable_db_instance.this[0]
    values = {
      supports_iam_database_authentication = true
      supports_storage_encryption          = false
    }
  }

  expect_failures = [data.aws_neptune_orderable_db_instance.this]
}
