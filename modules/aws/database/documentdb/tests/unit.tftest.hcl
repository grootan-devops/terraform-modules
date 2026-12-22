# Every run is a plan against the mock provider; nothing reaches AWS.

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
      availability_zone = "us-east-1a"
      vpc_id            = "vpc-0a1b2c3d4e5f60718"
    }
  }

  mock_data "aws_docdb_engine_version" {
    defaults = {
      parameter_group_family             = "docdb5.0"
      exportable_log_types               = ["audit", "profiler"]
      supports_log_exports_to_cloudwatch = true
    }
  }

  mock_data "aws_docdb_orderable_db_instance" {
    defaults = {
      availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]
    }
  }
}

# Subnets 1 and 2 sit in further AZs; every run that keeps the default network sees three AZs.
override_data {
  target = data.aws_subnet.this["1"]
  values = {
    availability_zone = "us-east-1b"
    vpc_id            = "vpc-0a1b2c3d4e5f60718"
  }
}

override_data {
  target = data.aws_subnet.this["2"]
  values = {
    availability_zone = "us-east-1c"
    vpc_id            = "vpc-0a1b2c3d4e5f60718"
  }
}

variables {
  application     = "orders"
  environment     = "dev"
  name            = "catalog"
  kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  engine_version  = "5.0.0"
  master_username = "docdbadmin"
  master_password = "Example-Passw0rd-1"
  network = {
    vpc_id                     = "vpc-0a1b2c3d4e5f60718"
    subnet_ids                 = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2", "subnet-0ccccccccccccccc3"]
    ingress_security_group_ids = ["sg-0123456789abcdef1"]
  }
}

# Positive runs

run "kms_key_empty_rejected" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "minimal_defaults" {
  command = plan

  assert {
    condition     = aws_docdb_cluster.this.cluster_identifier == "orders-dev-catalog" && aws_docdb_cluster.this.engine == "docdb" && aws_docdb_cluster.this.engine_version == "5.0.0"
    error_message = "The cluster is orders-dev-catalog on engine docdb 5.0.0."
  }

  assert {
    condition     = aws_docdb_cluster.this.storage_encrypted == true && aws_docdb_cluster.this.kms_key_id == var.kms_key_arn && output.kms_key_arn == var.kms_key_arn
    error_message = "Storage is encrypted with kms_key_arn and kms_key_arn is output."
  }

  assert {
    condition     = aws_docdb_cluster.this.allow_major_version_upgrade == false && aws_docdb_cluster.this.port == 27017
    error_message = "Major upgrades are off and the port is 27017."
  }

  assert {
    condition     = aws_docdb_cluster.this.master_username == "docdbadmin" && aws_docdb_cluster.this.master_password_wo_version == 1 && aws_docdb_cluster.this.snapshot_identifier == null
    error_message = "A new cluster sends the master user and password version 1 and no snapshot."
  }

  assert {
    condition     = aws_docdb_cluster.this.deletion_protection == true && aws_docdb_cluster.this.skip_final_snapshot == false && aws_docdb_cluster.this.final_snapshot_identifier == "orders-dev-catalog-final"
    error_message = "Deletion protection and the final snapshot are on by default."
  }

  assert {
    condition     = aws_docdb_cluster.this.backup_retention_period == 7 && aws_docdb_cluster.this.apply_immediately == false
    error_message = "Backups are kept 7 days and changes wait for the maintenance window."
  }

  assert {
    condition     = aws_docdb_cluster.this.enabled_cloudwatch_logs_exports == tolist(["audit"]) && length(module.log_group) == 1 && module.log_group["audit"].name == "/aws/docdb/orders-dev-catalog/audit"
    error_message = "Only the audit log is exported, to the module log group /aws/docdb/orders-dev-catalog/audit."
  }

  assert {
    condition     = aws_docdb_cluster_parameter_group.this.family == "docdb5.0" && aws_docdb_cluster_parameter_group.this.name == "orders-dev-catalog-docdb5-0"
    error_message = "The parameter group is orders-dev-catalog-docdb5-0 in family docdb5.0."
  }

  assert {
    condition = {
      for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.name => parameter.value
    } == { tls = "tls1.2+", audit_logs = "ddl", profiler = "disabled" }
    error_message = "The parameter group sets tls1.2+, audit_logs ddl and profiler disabled."
  }

  assert {
    condition     = length(aws_docdb_cluster_instance.this) == 3 && aws_docdb_cluster_instance.this["1"].identifier == "orders-dev-catalog-1" && aws_docdb_cluster_instance.this["3"].instance_class == "db.r6g.large"
    error_message = "Three db.r6g.large instances orders-dev-catalog-1 to -3 are planned."
  }

  assert {
    condition     = aws_docdb_subnet_group.this.name == "orders-dev-catalog" && length(aws_docdb_subnet_group.this.subnet_ids) == 3
    error_message = "The subnet group holds the three subnets."
  }

  assert {
    condition     = aws_security_group.this.vpc_id == var.network.vpc_id && length(aws_vpc_security_group_ingress_rule.this) == 1 && aws_vpc_security_group_ingress_rule.this["0"].referenced_security_group_id == "sg-0123456789abcdef1" && aws_vpc_security_group_ingress_rule.this["0"].from_port == 27017 && aws_vpc_security_group_ingress_rule.this["0"].to_port == 27017 && aws_vpc_security_group_ingress_rule.this["0"].ip_protocol == "tcp"
    error_message = "The module security group allows TCP 27017 from the client group only."
  }

  assert {
    condition     = aws_docdb_cluster.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-catalog", ManagedBy = "Terraform" })
    error_message = "The cluster carries the four governance tags."
  }

  assert {
    condition     = length(module.alarms) == 0 && output.alarm_arns == {}
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = output.id == "orders-dev-catalog" && output.name == "orders-dev-catalog"
    error_message = "id and name are the rendered name."
  }
}

run "full_object" {
  command = plan

  variables {
    engine_version = "8.0.0"
    instance_class = "db.r6g.xlarge"
    tags           = { CostCentre = "catalog" }
    network = {
      vpc_id                     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids                 = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2", "subnet-0ccccccccccccccc3"]
      ingress_security_group_ids = ["sg-0123456789abcdef1", "sg-0123456789abcdef2"]
      port                       = 27018
    }
    master_password_version = 2
    ha                      = { instance_count = 3 }
    backup                  = { retention_days = 35, preferred_window = "03:00-04:00" }
    deletion                = { protection = false, final_snapshot = false }
    maintenance             = { preferred_window = "sun:05:00-sun:06:00", apply_immediately = true }
    tls                     = "tls1.3+"
    logging = {
      exports           = ["audit", "profiler"]
      audit_events      = "ddl,dml_write"
      retention_in_days = 731
    }
    parameters = { profiler_threshold_ms = "200" }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
      disabled      = ["free_local_storage"]
      thresholds    = { cpu_utilization = 70 }
    }
  }

  assert {
    condition     = aws_docdb_cluster_parameter_group.this.family == "docdb8.0" && aws_docdb_cluster_parameter_group.this.name == "orders-dev-catalog-docdb8-0"
    error_message = "Engine 8.0 uses family docdb8.0."
  }

  assert {
    condition = {
      for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.name => parameter.value
    } == { tls = "tls1.3+", audit_logs = "ddl,dml_write", profiler = "enabled", profiler_threshold_ms = "200" }
    error_message = "The parameter group sets the module and caller parameters."
  }

  assert {
    condition     = aws_docdb_cluster.this.enabled_cloudwatch_logs_exports == tolist(["audit", "profiler"]) && length(module.log_group) == 2 && module.log_group["profiler"].name == "/aws/docdb/orders-dev-catalog/profiler"
    error_message = "Audit and profiler are exported to module log groups."
  }

  assert {
    condition     = aws_docdb_cluster.this.port == 27018 && aws_vpc_security_group_ingress_rule.this["1"].from_port == 27018 && length(aws_vpc_security_group_ingress_rule.this) == 2
    error_message = "Both client groups may reach port 27018."
  }

  assert {
    condition     = aws_docdb_cluster.this.deletion_protection == false && aws_docdb_cluster.this.skip_final_snapshot == true && aws_docdb_cluster.this.final_snapshot_identifier == null
    error_message = "deletion turns protection and the final snapshot off."
  }

  assert {
    condition     = aws_docdb_cluster.this.backup_retention_period == 35 && aws_docdb_cluster.this.preferred_backup_window == "03:00-04:00" && aws_docdb_cluster.this.preferred_maintenance_window == "sun:05:00-sun:06:00" && aws_docdb_cluster.this.apply_immediately == true && aws_docdb_cluster_instance.this["2"].apply_immediately == true
    error_message = "Backup and maintenance settings pass through."
  }

  assert {
    condition     = aws_docdb_cluster.this.master_password_wo_version == 2 && aws_docdb_cluster_instance.this["1"].instance_class == "db.r6g.xlarge"
    error_message = "The password version and instance class pass through."
  }

  assert {
    condition     = aws_docdb_cluster.this.tags["CostCentre"] == "catalog" && aws_docdb_cluster_instance.this["2"].tags["Name"] == "orders-dev-catalog-2"
    error_message = "Caller tags merge in and instances carry their own Name."
  }

  assert {
    condition = toset(keys(module.alarms[0].alarm_names)) == toset([
      "cpu_utilization_1", "cpu_utilization_2", "cpu_utilization_3",
      "freeable_memory_1", "freeable_memory_2", "freeable_memory_3",
      "connections_used_percent_1", "connections_used_percent_2", "connections_used_percent_3",
      "low_mem_throttled_1", "low_mem_throttled_2", "low_mem_throttled_3",
      "replica_lag", "volume_bytes_used",
    ])
    error_message = "Instance alarms are expanded per instance, free_local_storage is skipped, and both cluster alarms exist."
  }

  assert {
    condition     = module.alarms[0].alarm_names["cpu_utilization_1"] == "orders-dev-catalog-cpu_utilization_1"
    error_message = "Alarm names follow <rendered name>-<key>."
  }
}

run "restore_with_null_password" {
  command = plan

  variables {
    master_username = null
    master_password = null
    restore         = { snapshot_identifier = "orders-dev-catalog-final" }
  }

  assert {
    condition     = aws_docdb_cluster.this.snapshot_identifier == "orders-dev-catalog-final" && aws_docdb_cluster.this.master_password_wo_version == null
    error_message = "A restore sends the snapshot and no password version."
  }

  assert {
    condition     = aws_docdb_cluster.this.storage_encrypted == true && aws_docdb_cluster.this.kms_key_id == var.kms_key_arn
    error_message = "A restored cluster is encrypted with kms_key_arn."
  }
}

run "single_instance" {
  command = plan

  variables {
    ha     = { instance_count = 1 }
    alarms = { create = true }
  }

  assert {
    condition     = length(aws_docdb_cluster_instance.this) == 1 && aws_docdb_cluster_instance.this["1"].identifier == "orders-dev-catalog-1"
    error_message = "One instance is planned."
  }

  assert {
    condition = toset(keys(module.alarms[0].alarm_names)) == toset([
      "cpu_utilization_1", "freeable_memory_1", "connections_used_percent_1", "free_local_storage_1", "low_mem_throttled_1", "volume_bytes_used",
    ])
    error_message = "A single instance has no replica_lag alarm."
  }
}

run "long_name_truncated" {
  command = plan

  variables {
    name = "catalog-service-with-a-very-long-component-name-for-identifiers"
  }

  assert {
    condition     = length(aws_docdb_cluster.this.cluster_identifier) == 63 && endswith(aws_docdb_cluster.this.cluster_identifier, "-${substr(md5("orders-dev-catalog-service-with-a-very-long-component-name-for-identifiers"), 0, 5)}")
    error_message = "A long cluster identifier is truncated to 63 characters with a hash."
  }

  assert {
    condition     = alltrue([for instance in values(aws_docdb_cluster_instance.this) : length(instance.identifier) <= 63 && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", instance.identifier))])
    error_message = "Instance identifiers stay within 63 valid characters."
  }
}

# Negative runs: each fails on one rule.

run "rejects_bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_kms_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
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

run "rejects_engine_version_4" {
  command = plan

  variables {
    engine_version = "4.0.0"
  }

  expect_failures = [var.engine_version]
}

run "rejects_short_engine_version" {
  command = plan

  variables {
    engine_version = "5.0"
  }

  expect_failures = [var.engine_version]
}

run "rejects_serverless_class" {
  command = plan

  variables {
    instance_class = "db.serverless"
  }

  expect_failures = [var.instance_class]
}

run "rejects_nvme_class" {
  command = plan

  variables {
    instance_class = "db.r6gd.xlarge"
  }

  expect_failures = [var.instance_class]
}

run "rejects_class_not_offered_in_subnet_azs" {
  command = plan

  override_data {
    target = data.aws_docdb_orderable_db_instance.this
    values = {
      availability_zones = ["us-east-1a", "us-east-1d"]
    }
  }

  expect_failures = [data.aws_docdb_orderable_db_instance.this]
}

run "rejects_one_subnet" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_port_below_1150" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
      port       = 443
    }
  }

  expect_failures = [var.network]
}

run "rejects_subnet_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      availability_zone = "us-east-1b"
      vpc_id            = "vpc-0fedcba9876543210"
    }
  }

  expect_failures = [data.aws_subnet.this["1"]]
}

run "rejects_subnets_in_one_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      availability_zone = "us-east-1a"
      vpc_id            = "vpc-0a1b2c3d4e5f60718"
    }
  }

  override_data {
    target = data.aws_subnet.this["2"]
    values = {
      availability_zone = "us-east-1a"
      vpc_id            = "vpc-0a1b2c3d4e5f60718"
    }
  }

  expect_failures = [aws_docdb_subnet_group.this]
}

run "rejects_backup_retention_0" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "rejects_backup_retention_36" {
  command = plan

  variables {
    backup = { retention_days = 36 }
  }

  expect_failures = [var.backup]
}

run "rejects_instance_count_17" {
  command = plan

  variables {
    ha = { instance_count = 17 }
  }

  expect_failures = [var.ha]
}

run "rejects_tls_disabled" {
  command = plan

  variables {
    tls = "disabled"
  }

  expect_failures = [var.tls]
}

run "rejects_reserved_parameter" {
  command = plan

  variables {
    parameters = { tls = "disabled" }
  }

  expect_failures = [var.parameters]
}

run "rejects_audit_export_with_events_none" {
  command = plan

  variables {
    logging = { exports = ["audit"], audit_events = "none" }
  }

  expect_failures = [var.logging]
}

run "rejects_audit_events_without_export" {
  command = plan

  variables {
    logging = { exports = ["profiler"], audit_events = "ddl" }
  }

  expect_failures = [var.logging]
}

run "rejects_unknown_audit_event" {
  command = plan

  variables {
    logging = { audit_events = "ddl,writes" }
  }

  expect_failures = [var.logging]
}

run "rejects_export_not_exportable" {
  command = plan

  variables {
    logging = { exports = ["audit", "profiler"] }
  }

  override_data {
    target = data.aws_docdb_engine_version.this
    values = {
      parameter_group_family = "docdb5.0"
      exportable_log_types   = ["audit"]
    }
  }

  expect_failures = [data.aws_docdb_engine_version.this]
}

run "rejects_missing_password_without_restore" {
  command = plan

  variables {
    master_password = null
  }

  expect_failures = [var.master_password]
}

run "rejects_missing_username_without_restore" {
  command = plan

  variables {
    master_username = null
  }

  expect_failures = [var.master_username]
}

run "rejects_password_with_restore" {
  command = plan

  variables {
    master_username = null
    restore         = { snapshot_identifier = "orders-dev-catalog-final" }
  }

  expect_failures = [var.master_password]
}

run "rejects_unknown_alarm_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu = 70 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_unknown_alarm_disabled" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["volume_bytes_left"] }
  }

  expect_failures = [var.alarms]
}

run "rejects_name_over_length_limit" {
  command = plan

  variables {
    name = "a${join("", [for index in range(220) : "b"])}"
  }

  expect_failures = [var.name]
}

# Negative runs for the remaining single-input validations (standard 08 section 8.9).

run "rejects_bad_application_pattern" {
  command = plan

  variables {
    application = "Orders"
  }

  expect_failures = [var.application]
}

run "rejects_application_sg" {
  command = plan

  variables {
    application = "sg"
  }

  expect_failures = [var.application]
}

run "rejects_bad_name_pattern" {
  command = plan

  variables {
    name = "catalog--db"
  }

  expect_failures = [var.name]
}

run "rejects_too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "Key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_bad_characters" {
  command = plan

  variables {
    tags = { "Cost#Centre" = "catalog" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "catalog" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_case_duplicates" {
  command = plan

  variables {
    tags = { Owner = "a", owner = "b" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_governance_case_variant" {
  command = plan

  variables {
    tags = { managedby = "someone" }
  }

  expect_failures = [var.tags]
}

run "rejects_bad_username" {
  command = plan

  variables {
    master_username = "1admin"
  }

  expect_failures = [var.master_username]
}

run "rejects_short_password" {
  command = plan

  variables {
    master_password = "short"
  }

  expect_failures = [var.master_password]
}

run "rejects_password_with_at_sign" {
  command = plan

  variables {
    master_password = "Example@Passw0rd"
  }

  expect_failures = [var.master_password]
}

run "rejects_password_version_0" {
  command = plan

  variables {
    master_password_version = 0
  }

  expect_failures = [var.master_password_version]
}

run "rejects_bad_vpc_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-XYZ"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_bad_subnet_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-XYZ"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_duplicate_subnet" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa1"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_bad_ingress_group" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids                 = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
      ingress_security_group_ids = ["10.0.0.0/16"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_duplicate_ingress_group" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids                 = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
      ingress_security_group_ids = ["sg-0123456789abcdef1", "sg-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_bad_backup_window" {
  command = plan

  variables {
    backup = { preferred_window = "3:00-4:00" }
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

run "rejects_bad_maintenance_window" {
  command = plan

  variables {
    maintenance = { preferred_window = "Sun:05:00-Sun:06:00" }
  }

  expect_failures = [var.maintenance]
}

run "rejects_short_maintenance_window" {
  command = plan

  variables {
    maintenance = { preferred_window = "sun:05:00-sun:05:10" }
  }

  expect_failures = [var.maintenance]
}

run "rejects_bad_snapshot_identifier" {
  command = plan

  variables {
    master_username = null
    master_password = null
    restore         = { snapshot_identifier = "1-snapshot" }
  }

  expect_failures = [var.restore]
}

run "rejects_unknown_export" {
  command = plan

  variables {
    logging = { exports = ["audit", "slowquery"] }
  }

  expect_failures = [var.logging]
}

run "rejects_bad_log_retention" {
  command = plan

  variables {
    logging = { retention_in_days = 100 }
  }

  expect_failures = [var.logging]
}

run "rejects_bad_parameter_name" {
  command = plan

  variables {
    parameters = { "1bad" = "x" }
  }

  expect_failures = [var.parameters]
}

run "rejects_bad_sns_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "orders-dev-alerts" }
  }

  expect_failures = [var.alarms]
}

run "rejects_negative_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu_utilization = -1 } }
  }

  expect_failures = [var.alarms]
}
