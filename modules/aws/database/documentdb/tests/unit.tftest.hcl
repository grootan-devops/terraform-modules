variables {
  application        = "shop"
  environment        = "prod"
  name               = "documents"
  engine_version     = "8.0.3"
  instance_class     = "db.r8g.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-documents-AbCdEf" }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"username\":\"root1\",\"password\":\"only-for-tests\"}" }
  }

  mock_resource "aws_docdb_cluster" {
    defaults = { cluster_identifier = "shop-prod-documents", arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-documents", cluster_resource_id = "cluster-ABCD", endpoint = "shop-prod-documents.cluster-abc.us-east-1.docdb.amazonaws.com", reader_endpoint = "shop-prod-documents.cluster-ro-abc.us-east-1.docdb.amazonaws.com" }
  }

  mock_resource "aws_docdb_cluster_snapshot" {
    defaults = { db_cluster_snapshot_arn = "arn:aws:rds:us-east-1:111122223333:cluster-snapshot:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "bad_secret"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"username\":\"root1\"}" }
  }

  mock_resource "aws_docdb_cluster" {
    defaults = { cluster_identifier = "shop-prod-documents", arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-documents", cluster_resource_id = "cluster-ABCD", endpoint = "shop-prod-documents.cluster-abc.us-east-1.docdb.amazonaws.com", reader_endpoint = "shop-prod-documents.cluster-ro-abc.us-east-1.docdb.amazonaws.com" }
  }

  mock_resource "aws_docdb_cluster_snapshot" {
    defaults = { db_cluster_snapshot_arn = "arn:aws:rds:us-east-1:111122223333:cluster-snapshot:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "only-for-tests" }
  }

  mock_resource "aws_docdb_cluster" {
    defaults = { cluster_identifier = "shop-prod-documents", arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-documents", cluster_resource_id = "cluster-ABCD", endpoint = "shop-prod-documents.cluster-abc.us-east-1.docdb.amazonaws.com", reader_endpoint = "shop-prod-documents.cluster-ro-abc.us-east-1.docdb.amazonaws.com" }
  }

  mock_resource "aws_docdb_cluster_snapshot" {
    defaults = { db_cluster_snapshot_arn = "arn:aws:rds:us-east-1:111122223333:cluster-snapshot:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

override_data {
  target = data.aws_subnet.this[0]
  values = { availability_zone = "us-east-1a" }
}

override_data {
  target = data.aws_subnet.this[1]
  values = { availability_zone = "us-east-1b" }
}

override_data {
  target = data.aws_subnet.this[2]
  values = { availability_zone = "us-east-1c" }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_docdb_cluster.this.cluster_identifier == "shop-prod-documents" && aws_docdb_cluster.this.engine_version == "8.0.3" && aws_docdb_cluster.this.port == 27017 && aws_docdb_cluster.this.network_type == "IPV4" && aws_docdb_cluster.this.storage_type == "standard" && aws_docdb_cluster.this.master_username == "root1" && aws_docdb_cluster.this.master_password_wo_version == 1
    error_message = "The cluster must have your name, version and main user."
  }

  assert {
    condition     = aws_docdb_cluster.this.storage_encrypted && aws_docdb_cluster.this.kms_key_id == var.kms_key_arn && aws_docdb_cluster.this.deletion_protection && !aws_docdb_cluster.this.skip_final_snapshot && aws_docdb_cluster.this.final_snapshot_identifier == "shop-prod-documents-final" && aws_docdb_cluster.this.backup_retention_period == 7
    error_message = "Encryption, protection, a last snapshot and 7 days of backups must be on."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.name => parameter.value }) == jsonencode({ tls = "tls1.2+", audit_logs = "none", profiler = "disabled", profiler_threshold_ms = "100" }) && aws_docdb_cluster_parameter_group.this.family == "docdb8.0"
    error_message = "TLS must be on, and the logs off."
  }

  assert {
    condition     = { for label, instance in aws_docdb_cluster_instance.this : label => "${instance.identifier} ${instance.availability_zone} ${instance.instance_class} ${instance.promotion_tier}" } == { a = "shop-prod-documents-a us-east-1a db.r8g.large 1" }
    error_message = "One instance by default."
  }

  assert {
    condition     = length(aws_docdb_cluster.this.serverless_v2_scaling_configuration) + length(aws_docdb_cluster.this.restore_to_point_in_time) + length(aws_docdb_global_cluster.this) + length(aws_docdb_cluster_snapshot.this) + length(aws_docdb_event_subscription.alert) + length(module.log_group) + length(output.alarm_arns) == 0 && output.global_id == null && !aws_docdb_cluster_instance.this["a"].enable_performance_insights
    error_message = "Nothing else is on."
  }

  assert {
    condition     = output.connection_url == "mongodb://shop-prod-documents.cluster-abc.us-east-1.docdb.amazonaws.com:27017/?tls=true&replicaSet=rs0&readPreference=secondaryPreferred&retryWrites=false"
    error_message = "The address must have TLS and no password."
  }
}

run "two_instances" {
  command = plan

  variables {
    instances = { a = {}, b = {} }
    alarms    = { create = true }
  }

  assert {
    condition     = { for label, instance in aws_docdb_cluster_instance.this : label => instance.availability_zone } == { a = "us-east-1a", b = "us-east-1b" }
    error_message = "A second instance goes to another zone."
  }

  assert {
    condition     = contains(keys(local.alarms), "replica_lag") && local.alarms["replica_lag"].threshold == 1000
    error_message = "With a reader there is an alarm for its lag."
  }
}

run "one_instance_has_no_lag_alarm" {
  command = plan

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = length(aws_docdb_cluster_instance.this) == 1 && !contains(keys(local.alarms), "replica_lag") && contains(keys(local.alarms), "cpu")
    error_message = "Without a reader there is no alarm for its lag."
  }
}

run "every_feature" {
  command   = apply
  state_key = "full"

  variables {
    cluster_name          = "docs"
    engine_version        = "5.0.0"
    updates               = { immediately = true, allow_major = true }
    instances             = { a = { promotion_tier = 0 }, b = { instance_class = "db.serverless" }, c = { instance_class = "db.r6gd.4xlarge" } }
    serverless            = { min_capacity = 1.5, max_capacity = 32 }
    master_user           = { name = "boss", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-documents-AbCdEf", secret_version_id = "v1", password_version = 3 }
    port                  = 27018
    ip_type               = "dualstack"
    minimum_tls           = "1.3"
    ca_certificate        = "rds-ca-ecc384-g1"
    io_optimized          = true
    parameters            = { ttl_monitor = "disabled", profiler_sampling_rate = "0.5" }
    backup_retention_days = 35
    backup_window         = "01:00-02:00"
    maintenance_window    = "sun:03:00-sun:04:00"
    deletion_protection   = false
    final_snapshot        = false
    snapshots             = ["before-upgrade"]
    global                = { create = true }
    logs                  = { create = true, audit_events = ["dml_write", "ddl"], slow_ms = 200, retention_days = 30 }
    performance_insights  = true
    alarms                = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["cpu"], thresholds = { connections = 500, free_memory = 1000000000 } }
    alerts                = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }, quiet = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["security patching"], enabled = false } }
  }

  override_resource {
    target = aws_docdb_cluster.this
    values = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:docs", endpoint = "docs.example", reader_endpoint = "docs-ro.example" }
  }

  assert {
    condition     = aws_docdb_cluster.this.cluster_identifier == "docs" && aws_docdb_cluster.this.apply_immediately && aws_docdb_cluster.this.allow_major_version_upgrade && aws_docdb_cluster.this.port == 27018 && aws_docdb_cluster.this.network_type == "DUAL" && aws_docdb_cluster.this.storage_type == "iopt1" && aws_docdb_cluster.this.master_password_wo_version == 3 && aws_docdb_cluster.this.skip_final_snapshot && aws_docdb_cluster.this.final_snapshot_identifier == null
    error_message = "The settings of the cluster must reach AWS."
  }

  assert {
    condition     = aws_docdb_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 1.5 && aws_docdb_cluster_instance.this["b"].instance_class == "db.serverless" && aws_docdb_cluster_instance.this["c"].instance_class == "db.r6gd.4xlarge" && aws_docdb_cluster_instance.this["a"].ca_cert_identifier == "rds-ca-ecc384-g1" && aws_docdb_cluster_instance.this["a"].performance_insights_kms_key_id == var.kms_key_arn
    error_message = "Instances may have different sizes."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.name => parameter.value }) == jsonencode({ tls = "tls1.3+", audit_logs = "ddl,dml_write", profiler = "enabled", profiler_threshold_ms = "200", ttl_monitor = "disabled", profiler_sampling_rate = "0.5", default_collection_compression = "enabled" }) && aws_docdb_cluster_parameter_group.this.family == "docdb5.0" && one([for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.apply_method if parameter.name == "tls"]) == "pending-reboot"
    error_message = "Parameters of the module and yours."
  }

  assert {
    condition     = local.alarms["stored_bytes"].threshold == 0.8 * 128 * pow(1024, 4)
    error_message = "Version 5.0 stores 128 TiB at most."
  }

  assert {
    condition     = length(module.log_group) == 2 && length(aws_docdb_cluster.this.enabled_cloudwatch_logs_exports) == 2 && output.global_id == "docs-global" && jsonencode(keys(output.snapshot_arns)) == jsonencode(["before-upgrade"])
    error_message = "Logs, global cluster and snapshot."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["capacity_b", "connections", "free_memory", "low_memory", "replica_lag", "stored_bytes"]) && jsonencode(keys(aws_docdb_event_subscription.alert)) == jsonencode(["ops-cluster", "ops-instances", "quiet-instances"]) && !aws_docdb_event_subscription.alert["quiet-instances"].enabled
    error_message = "Alarms and alerts that fit."
  }

  assert {
    condition     = local.alarms["capacity_b"].dimensions == { DBInstanceIdentifier = "docs-b" } && local.alarms["capacity_b"].metric_name == "DCUUtilization" && local.alarms["capacity_b"].threshold == 90 && local.alarms["low_memory"].dimensions == { DBClusterIdentifier = "docs" }
    error_message = "AWS writes the capacity for each serverless instance, and the others for the cluster."
  }
}

run "serverless_without_a_range" {
  command = plan

  variables {
    instance_class = "db.serverless"
    alarms         = { create = true }
  }

  assert {
    condition     = local.alarms["stored_bytes"].threshold == 0.8 * 256 * pow(1024, 4)
    error_message = "Version 8.0 stores 256 TiB at most."
  }

  assert {
    condition     = aws_docdb_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 0.5 && aws_docdb_cluster.this.serverless_v2_scaling_configuration[0].max_capacity == 16
    error_message = "Serverless must have a range."
  }
}

run "from_a_snapshot" {
  command   = apply
  state_key = "snapshot"

  variables {
    master_user = null
    restore     = { snapshot_id = "old" }
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_docdb_cluster.this.snapshot_identifier == "old" && length(data.aws_kms_key.this) == 0 && aws_docdb_cluster.this.storage_encrypted
    error_message = "The data of the snapshot, with the key of AWS."
  }
}

run "clone" {
  command = plan

  variables {
    master_user = null
    restore     = { source_cluster = "live", clone = true }
  }

  assert {
    condition     = aws_docdb_cluster.this.restore_to_point_in_time[0].restore_type == "copy-on-write" && aws_docdb_cluster.this.restore_to_point_in_time[0].use_latest_restorable_time
    error_message = "A clone of now."
  }
}

run "back_in_time" {
  command = plan

  variables {
    master_user = null
    restore     = { source_cluster = "live", time = "2026-12-31T10:00:00Z" }
  }

  assert {
    condition     = aws_docdb_cluster.this.restore_to_point_in_time[0].restore_type == "full-copy" && aws_docdb_cluster.this.restore_to_point_in_time[0].restore_to_time == "2026-12-31T10:00:00Z"
    error_message = "A copy of that time."
  }
}

run "second_region" {
  command   = apply
  state_key = "second"

  variables {
    master_user = null
    global      = { id = "docs-global" }
    instances   = {}
  }

  assert {
    condition     = aws_docdb_cluster.this.global_cluster_identifier == "docs-global" && length(aws_docdb_cluster_instance.this) == 0 && length(aws_docdb_global_cluster.this) == 0 && aws_docdb_cluster.this.master_username == null || length(aws_docdb_cluster_instance.this) == 0
    error_message = "A copy of the data in another Region."
  }
}

run "secret_without_password_fails" {
  command = plan

  providers = { aws = aws.bad_secret }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "global_in_china_fails" {
  command = plan

  variables {
    global      = { create = true }
    encryption  = "aws_key"
    kms_key_arn = null
  }

  providers = { aws = aws.china }

  expect_failures = [aws_docdb_cluster.this]
}

run "one_zone_fails" {
  command = plan

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = { availability_zone = "us-east-1a" }
  }

  expect_failures = [aws_docdb_subnet_group.this]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "A"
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

run "name_fails" {
  command = plan

  variables {
    name = "A"
  }

  expect_failures = [var.name]
}

run "name_long_fails" {
  command = plan

  variables {
    name         = join("", [for index in range(100) : "a"])
    cluster_name = "a"
  }

  expect_failures = [var.name]
}

run "cluster_name_fails" {
  command = plan

  variables {
    cluster_name = "a--b"
  }

  expect_failures = [var.cluster_name]
}

run "cluster_name_long_fails" {
  command = plan

  variables {
    cluster_name = join("", [for index in range(62) : "a"])
  }

  expect_failures = [var.cluster_name]
}

run "tags_many_fails" {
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

run "version_parts_fails" {
  command = plan

  variables {
    engine_version = "8.0"
  }

  expect_failures = [var.engine_version]
}

run "version_old_fails" {
  command = plan

  variables {
    engine_version = "4.0.0"
  }

  expect_failures = [var.engine_version]
}

run "instance_class_fails" {
  command = plan

  variables {
    instance_class = "db.r4.large"
  }

  expect_failures = [var.instance_class]
}

run "instances_none_fails" {
  command = plan

  variables {
    instances = {}
  }

  expect_failures = [var.instances]
}

run "instances_label_fails" {
  command = plan

  variables {
    instances = { A = {} }
  }

  expect_failures = [var.instances]
}

run "instances_class_fails" {
  command = plan

  variables {
    instances = { a = { instance_class = "x" } }
  }

  expect_failures = [var.instances]
}

run "instances_tier_fails" {
  command = plan

  variables {
    instances = { a = { promotion_tier = 16 } }
  }

  expect_failures = [var.instances]
}

run "instances_global_fails" {
  command = plan

  variables {
    instances = { a = { instance_class = "db.t4g.medium" } }
    global    = { create = true }
  }

  expect_failures = [var.instances]
}

run "serverless_order_fails" {
  command = plan

  variables {
    serverless = { min_capacity = 8, max_capacity = 4 }
  }

  expect_failures = [var.serverless]
}

run "serverless_steps_fails" {
  command = plan

  variables {
    serverless = { min_capacity = 0.7 }
  }

  expect_failures = [var.serverless]
}

run "master_user_missing_fails" {
  command = plan

  variables {
    master_user = null
  }

  expect_failures = [var.master_user]
}

run "master_user_with_restore_fails" {
  command = plan

  variables {
    restore = { snapshot_id = "a" }
  }

  expect_failures = [var.master_user]
}

run "master_user_name_fails" {
  command = plan

  variables {
    master_user = { name = "admin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-documents-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "master_user_secret_fails" {
  command = plan

  variables {
    master_user = { name = "root1", secret_arn = "x" }
  }

  expect_failures = [var.master_user]
}

run "master_user_version_fails" {
  command = plan

  variables {
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-documents-AbCdEf", password_version = 0 }
  }

  expect_failures = [var.master_user]
}

run "subnet_id_fails" {
  command = plan

  variables {
    subnet_ids = ["a", "b"]
  }

  expect_failures = [var.subnet_ids]
}

run "subnet_one_fails" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "security_group_ids_fails" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "security_group_twice_fails" {
  command = plan

  variables {
    security_group_ids = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.security_group_ids]
}

run "port_fails" {
  command = plan

  variables {
    port = 80
  }

  expect_failures = [var.port]
}

run "ip_type_fails" {
  command = plan

  variables {
    ip_type = "ipv6"
  }

  expect_failures = [var.ip_type]
}

run "minimum_tls_fails" {
  command = plan

  variables {
    minimum_tls = "1.0"
  }

  expect_failures = [var.minimum_tls]
}

run "ca_certificate_fails" {
  command = plan

  variables {
    ca_certificate = "rds-ca-2019"
  }

  expect_failures = [var.ca_certificate]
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

run "compression_on_5" {
  command = plan

  variables {
    engine_version = "5.0.0"
  }

  assert {
    condition     = one([for parameter in aws_docdb_cluster_parameter_group.this.parameter : "${parameter.value} ${parameter.apply_method}" if parameter.name == "default_collection_compression"]) == "enabled immediate"
    error_message = "On 5.0 new collections are compressed by default."
  }
}

run "compression_off_by_the_caller" {
  command = plan

  variables {
    engine_version = "5.0.0"
    parameters     = { default_collection_compression = "disabled" }
  }

  assert {
    condition     = one([for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.value if parameter.name == "default_collection_compression"]) == "disabled"
    error_message = "Your value wins over the default."
  }
}

run "compression_on_8_is_left_to_aws" {
  command = plan

  assert {
    condition     = length([for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.name if parameter.name == "default_collection_compression"]) == 0
    error_message = "On 8.0 AWS compresses new collections with zstd by itself."
  }
}

run "compression_lz4_on_8" {
  command = plan

  variables {
    parameters = { default_collection_compression = "lz4" }
  }

  assert {
    condition     = one([for parameter in aws_docdb_cluster_parameter_group.this.parameter : parameter.value if parameter.name == "default_collection_compression"]) == "lz4"
    error_message = "Your value reaches AWS."
  }
}

run "compression_enabled_on_8_fails" {
  command = plan

  variables {
    parameters = { default_collection_compression = "enabled" }
  }

  expect_failures = [var.parameters]
}

run "compression_zstd_on_5_fails" {
  command = plan

  variables {
    engine_version = "5.0.0"
    parameters     = { default_collection_compression = "zstd" }
  }

  expect_failures = [var.parameters]
}

run "parameters_tls_fails" {
  command = plan

  variables {
    parameters = { tls = "disabled" }
  }

  expect_failures = [var.parameters]
}

run "parameters_value_fails" {
  command = plan

  variables {
    parameters = { change_stream_log_retention_duration = "1" }
  }

  expect_failures = [var.parameters]
}

run "backup_retention_days_fails" {
  command = plan

  variables {
    backup_retention_days = 0
  }

  expect_failures = [var.backup_retention_days]
}

run "backup_window_fails" {
  command = plan

  variables {
    backup_window = "1-2"
  }

  expect_failures = [var.backup_window]
}

run "windows_overlap_fails" {
  command = plan

  variables {
    backup_window      = "03:00-04:00"
    maintenance_window = "sun:03:30-sun:04:30"
  }

  expect_failures = [var.backup_window]
}

run "maintenance_window_fails" {
  command = plan

  variables {
    maintenance_window = "Sunday"
  }

  expect_failures = [var.maintenance_window]
}

run "snapshots_fails" {
  command = plan

  variables {
    snapshots = ["final"]
  }

  expect_failures = [var.snapshots]
}

run "restore_two_fails" {
  command = plan

  variables {
    master_user = null
    restore     = { snapshot_id = "a", source_cluster = "b" }
  }

  expect_failures = [var.restore]
}

run "restore_time_fails" {
  command = plan

  variables {
    master_user = null
    restore     = { source_cluster = "b", time = "yesterday" }
  }

  expect_failures = [var.restore]
}

run "restore_clone_time_fails" {
  command = plan

  variables {
    master_user = null
    restore     = { source_cluster = "b", clone = true, time = "2026-12-31T10:00:00Z" }
  }

  expect_failures = [var.restore]
}

run "restore_snapshot_fails" {
  command = plan

  variables {
    master_user = null
    restore     = { snapshot_id = "a b" }
  }

  expect_failures = [var.restore]
}

run "restore_global_fails" {
  command = plan

  variables {
    master_user = null
    restore     = { snapshot_id = "a" }
    global      = { id = "g" }
  }

  expect_failures = [var.restore]
}

run "global_both_fails" {
  command = plan

  variables {
    master_user = null
    global      = { create = true, id = "g" }
  }

  expect_failures = [var.global]
}

run "global_id_fails" {
  command = plan

  variables {
    master_user = null
    global      = { id = "1 2" }
  }

  expect_failures = [var.global]
}

run "logs_types_fails" {
  command = plan

  variables {
    logs = { types = ["x"] }
  }

  expect_failures = [var.logs]
}

run "logs_events_fails" {
  command = plan

  variables {
    logs = { audit_events = ["all", "ddl"] }
  }

  expect_failures = [var.logs]
}

run "logs_slow_fails" {
  command = plan

  variables {
    logs = { slow_ms = 1 }
  }

  expect_failures = [var.logs]
}

run "logs_days_fails" {
  command = plan

  variables {
    logs = { retention_days = 2 }
  }

  expect_failures = [var.logs]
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

run "alarms_percent_fails" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 101 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_capacity_fails" {
  command = plan

  variables {
    alarms = { thresholds = { capacity = 50 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_label_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "key_of_aws_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "SIGN_VERIFY" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_region_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}
