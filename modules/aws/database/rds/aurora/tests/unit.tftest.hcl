variables {
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine             = "aurora-postgresql"
  engine_version     = "17.7"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-orders-AbCdEf" }
}

mock_provider "aws" {
  mock_resource "aws_db_subnet_group" {
    defaults = { region = "eu-central-1", arn = "arn:aws:rds:eu-central-1:111122223333:subgrp:shop-prod-orders" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      id             = "11111111-1111-4111-8111-111111111111"
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"username\":\"root1\",\"password\":\"only-for-tests\"}" }
  }

  mock_resource "aws_rds_shard_group" {
    defaults = { endpoint = "shop-prod-orders.limitless-abc.eu-central-1.rds.amazonaws.com" }
  }

  mock_data "aws_rds_clusters" {
    defaults = { cluster_identifiers = [] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_rds_cluster" {
    defaults = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      reader_endpoint       = "shop-prod-orders.cluster-ro-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "17.7"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:eu-central-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-abc.eu-central-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_rds_cluster_endpoint" {
    defaults = { endpoint = "reports.cluster-custom-abc.eu-central-1.rds.amazonaws.com" }
  }

  mock_resource "aws_rds_global_cluster" {
    defaults = {
      id                    = "shop-prod-orders-global"
      arn                   = "arn:aws:rds::111122223333:global-cluster:shop-prod-orders-global"
      endpoint              = "shop-prod-orders-global.global-abc.global.rds.amazonaws.com"
      engine_version_actual = "17.7"
    }
  }

  mock_resource "aws_rds_cluster_activity_stream" {
    defaults = { kinesis_stream_name = "aws-rds-das-cluster-ABCDEFGHIJKL01234" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "cn-north-1", arn = "arn:aws-cn:rds:cn-north-1:111122223333:subgrp:shop-prod-orders" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_rds_cluster" {
    defaults = { engine_version_actual = "17.7" }
  }
}

mock_provider "aws" {
  alias = "password_with_space"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "only for tests" }
  }
}

mock_provider "aws" {
  alias = "secret_without_password"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"username\":\"root1\"}" }
  }
}

mock_provider "aws" {
  alias = "password_with_slash"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "only/for/tests" }
  }
}

mock_provider "aws" {
  alias = "plain_password"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "only-for-tests" }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_rds_cluster.this.cluster_identifier == "shop-prod-orders" && aws_rds_cluster.this.engine == "aurora-postgresql" && aws_rds_cluster.this.engine_version == "17.7" && aws_rds_cluster.this.port == 5432
    error_message = "The cluster must have the base name, your engine and its usual port."
  }

  assert {
    condition     = toset(keys(aws_rds_cluster_instance.this)) == toset(["a"]) && alltrue([for label, instance in aws_rds_cluster_instance.this : instance.identifier == "shop-prod-orders-${label}" && instance.instance_class == "db.serverless" && instance.promotion_tier == 1 && !instance.publicly_accessible && instance.cluster_identifier == aws_rds_cluster.this.id && instance.copy_tags_to_snapshot && instance.auto_minor_version_upgrade && !instance.apply_immediately])
    error_message = "One private serverless instance by default."
  }

  assert {
    condition     = aws_rds_cluster.this.serverlessv2_scaling_configuration[0].min_capacity == 0 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].max_capacity == 4 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].seconds_until_auto_pause == 300
    error_message = "Serverless must pause after 5 minutes and stop growing at 4 ACU."
  }

  assert {
    condition     = aws_rds_cluster.this.storage_encrypted && aws_rds_cluster.this.kms_key_id == var.kms_key_arn && aws_rds_cluster.this.storage_type == "aurora" && aws_rds_cluster.this.network_type == "IPV4"
    error_message = "The data must be encrypted with your key, on standard storage."
  }

  assert {
    condition     = aws_rds_cluster.this.master_username == "root1" && aws_rds_cluster.this.master_password_wo_version == 1 && aws_rds_cluster.this.master_password == null && aws_rds_cluster.this.manage_master_user_password == null
    error_message = "The password must go only through the write-only argument."
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection && !aws_rds_cluster.this.skip_final_snapshot && aws_rds_cluster.this.final_snapshot_identifier == "shop-prod-orders-final-${substr(terraform_data.created.id, 0, 8)}" && aws_rds_cluster.this.copy_tags_to_snapshot && aws_rds_cluster.this.backup_retention_period == 7
    error_message = "The cluster must be protected, with 7 days of backups and a last snapshot with its own name."
  }

  assert {
    condition     = aws_rds_cluster.this.iam_database_authentication_enabled && !aws_rds_cluster.this.enable_http_endpoint && !aws_rds_cluster.this.enable_global_write_forwarding && aws_rds_cluster.this.global_cluster_identifier == null && aws_rds_cluster.this.source_region == null
    error_message = "IAM login is on, and the other ways in are off."
  }

  assert {
    condition     = aws_rds_cluster.this.auto_minor_version_upgrade && !aws_rds_cluster.this.allow_major_version_upgrade && !aws_rds_cluster.this.apply_immediately && aws_rds_cluster.this.engine_lifecycle_support == "open-source-rds-extended-support-disabled"
    error_message = "Minor updates come in the window, and Extended Support is off."
  }

  assert {
    condition     = aws_rds_cluster.this.database_insights_mode == "standard" && aws_rds_cluster.this.performance_insights_enabled && aws_rds_cluster.this.performance_insights_retention_period == 7 && aws_rds_cluster.this.performance_insights_kms_key_id == var.kms_key_arn && local.monitoring_role == null && alltrue([for instance in aws_rds_cluster_instance.this : instance.monitoring_interval == 0])
    error_message = "Only the free insights are on, with your key."
  }

  assert {
    condition     = aws_rds_cluster.this.vpc_security_group_ids == toset(["sg-0a1b2c3d4e5f60001"]) && aws_rds_cluster.this.db_subnet_group_name == "shop-prod-orders" && length(aws_db_subnet_group.this.subnet_ids) == 3
    error_message = "The cluster must use your subnets and security groups."
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.name == "shop-prod-orders-aurora-postgresql17" && aws_rds_cluster_parameter_group.this.family == "aurora-postgresql17" && { for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.name => parameter.value } == { "rds.force_ssl" = "1" } && aws_rds_cluster.this.db_cluster_parameter_group_name == "shop-prod-orders-aurora-postgresql17"
    error_message = "TLS must be forced, and nothing else set."
  }

  assert {
    condition     = aws_rds_cluster.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" }) && aws_rds_cluster_instance.this["a"].tags["Name"] == "shop-prod-orders-a" && aws_db_subnet_group.this.tags["ManagedBy"] == "Terraform"
    error_message = "Everything must have the governance tags."
  }

  assert {
    condition     = length(aws_rds_global_cluster.this) == 0 && length(aws_rds_cluster_endpoint.this) == 0 && length(aws_appautoscaling_target.readers) == 0 && length(aws_rds_cluster_role_association.this) == 0 && length(aws_rds_cluster_activity_stream.this) == 0 && length(aws_rds_integration.this) == 0 && length(module.log_group) == 0 && length(module.role) == 0 && length(module.proxy) == 0 && output.proxy == null && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Nothing optional must exist."
  }

  assert {
    condition     = output.id == aws_rds_cluster.this.id && output.arn == "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders" && output.resource_id == "cluster-ABCDEFGHIJKL01234" && output.endpoint == "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com" && output.reader_endpoint == "shop-prod-orders.cluster-ro-abc.eu-central-1.rds.amazonaws.com" && output.port == 5432
    error_message = "The outputs must name the cluster."
  }

  assert {
    condition     = output.connect_policy_json == null && output.global_id == null && output.global_endpoint == null && output.activity_stream_name == null && length(output.custom_endpoints) == 0 && length(output.alarm_arns) == 0
    error_message = "Outputs of features that are off must be empty."
  }
}

run "nulls" {
  command   = apply
  state_key = "nulls"

  variables {
    cluster_name             = null
    tags                     = null
    instance_class           = null
    instances                = null
    serverless               = null
    limitless                = null
    reader_auto_scaling      = null
    endpoints                = null
    port                     = null
    public_access            = null
    proxy                    = null
    encryption               = null
    database_name            = null
    iam_login                = null
    iam_users                = null
    data_api                 = null
    parameters               = null
    associated_roles         = null
    integrations             = null
    activity_stream          = null
    global                   = null
    restore                  = null
    backup_retention_days    = null
    backup_window            = null
    maintenance_window       = null
    updates                  = null
    deletion_protection      = null
    final_snapshot           = null
    io_optimized             = null
    insights                 = null
    enhanced_monitoring      = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    logs                     = null
    alarms                   = null
    alerts                   = null
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_identifier == "shop-prod-orders" && aws_rds_cluster.this.port == 5432 && length(aws_rds_cluster_instance.this) == 1 && aws_rds_cluster.this.deletion_protection && aws_rds_cluster.this.iam_database_authentication_enabled && aws_rds_cluster.this.backup_retention_period == 7 && aws_rds_cluster.this.database_insights_mode == "standard" && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    instances           = { a = { instance_class = null, promotion_tier = null, availability_zone = null } }
    serverless          = { min_capacity = null, max_capacity = null, pause_after_seconds = null }
    endpoints           = { all = { type = null, instances = null, excluded_instances = null } }
    master_user         = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-orders-AbCdEf", secret_version_id = null, password_version = null }
    updates             = { auto_minor = null, allow_major = null, immediately = null }
    enhanced_monitoring = { interval_seconds = null }
    logs                = { create = null, types = null, retention_days = null }
    alarms              = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts              = { ops = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_rds_cluster_instance.this["a"].promotion_tier == 1 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].max_capacity == 4 && aws_rds_cluster_endpoint.this["all"].custom_endpoint_type == "READER" && aws_rds_cluster.this.auto_minor_version_upgrade && aws_rds_cluster.this.master_password_wo_version == 1 && length(module.log_group) == 0 && aws_cloudwatch_event_rule.alert["ops"].state == "ENABLED"
    error_message = "null fields must use the defaults."
  }
}

run "mysql" {
  command   = apply
  state_key = "mysql"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      engine_version_actual = "8.0.mysql_aurora.3.10.0"
    }
  }

  variables {
    engine           = "aurora-mysql"
    engine_version   = "8.0.mysql_aurora.3.10.0"
    database_name    = "shop"
    parameters       = { slow_query_log = "1", aws_default_s3_role = "arn:aws:iam::111122223333:role/orders-s3" }
    associated_roles = { files = "arn:aws:iam::111122223333:role/orders-s3" }
    logs             = { create = true }
    alarms           = { create = true }
  }

  assert {
    condition     = aws_rds_cluster.this.port == 3306 && aws_rds_cluster.this.database_name == "shop" && aws_rds_cluster_parameter_group.this.family == "aurora-mysql8.0" && aws_rds_cluster_parameter_group.this.name == "shop-prod-orders-aurora-mysql8-0"
    error_message = "MySQL must have its own port and family."
  }

  assert {
    condition     = { for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { aws_default_s3_role = ["arn:aws:iam::111122223333:role/orders-s3", "pending-reboot"], require_secure_transport = ["ON", "immediate"], slow_query_log = ["1", "immediate"] }
    error_message = "TLS must be forced, and only known parameters change at once."
  }

  assert {
    condition     = aws_rds_cluster_role_association.this["files"].feature_name == null && aws_rds_cluster_role_association.this["files"].role_arn == "arn:aws:iam::111122223333:role/orders-s3"
    error_message = "MySQL roles have no feature."
  }

  assert {
    condition     = aws_rds_cluster.this.enabled_cloudwatch_logs_exports == toset(["error"]) && toset(keys(output.alarm_arns)) == toset(["capacity", "cpu", "memory", "volume_space"])
    error_message = "MySQL has its own logs and alarms."
  }
}

run "mysql_84" {
  command   = apply
  state_key = "mysql_84"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      engine_version_actual = "8.4.mysql_aurora.8.4.7"
    }
  }

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.4.mysql_aurora.8.4.7"
    logs           = { create = true, types = ["audit", "error", "general", "slowquery", "instance", "iam-db-auth-error"], retention_days = 0 }
    parameters     = { server_audit_events = "CONNECT" }
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.family == "aurora-mysql8.4" && length(aws_rds_cluster.this.enabled_cloudwatch_logs_exports) == 6
    error_message = "MySQL 8.4 must have its own family and every log."
  }

  assert {
    condition     = { for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.name => parameter.value } == { general_log = "1", require_secure_transport = "ON", server_audit_events = "CONNECT", server_audit_logging = "1", slow_query_log = "1" }
    error_message = "The engine must write the logs that go to CloudWatch, and your own values win."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    logs        = { create = true }
  }

  assert {
    condition     = aws_rds_cluster.this.storage_encrypted && length(data.aws_kms_key.this) == 0 && module.log_group["postgresql"].kms_key_arn == null
    error_message = "The AWS key must still encrypt, and no key of yours is read."
  }
}

run "integration_with_aws_key" {
  command   = apply
  state_key = "integration_with_aws_key"

  variables {
    encryption   = "aws_key"
    kms_key_arn  = null
    integrations = { sales = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x", data_filter = "include: orders.*.*" } }
  }

  assert {
    condition     = aws_rds_integration.this["sales"].additional_encryption_context == null
    error_message = "Without your key, AWS takes its own and no context."
  }
}

run "key_id" {
  command   = apply
  state_key = "key_id"

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = aws_rds_cluster.this.kms_key_id == "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "A key ID must reach the cluster as its ARN."
  }
}

run "fixed_and_serverless" {
  command   = apply
  state_key = "fixed_and_serverless"

  variables {
    instance_class = "db.r8g.large"
    serverless     = { min_capacity = 0.5, max_capacity = 256 }
    instances = {
      writer  = { promotion_tier = 0, availability_zone = "eu-central-1a" }
      reader  = { promotion_tier = 1, availability_zone = "eu-central-1b" }
      reports = { promotion_tier = 15, instance_class = "db.serverless" }
    }
    endpoints = {
      reports = { instances = ["reports"] }
      app     = { type = "any", excluded_instances = ["reports"] }
    }
  }

  assert {
    condition     = aws_rds_cluster_instance.this["writer"].instance_class == "db.r8g.large" && aws_rds_cluster_instance.this["writer"].availability_zone == "eu-central-1a" && aws_rds_cluster_instance.this["writer"].promotion_tier == 0 && aws_rds_cluster_instance.this["reports"].instance_class == "db.serverless" && aws_rds_cluster_instance.this["reports"].promotion_tier == 15
    error_message = "Each instance must have its own settings."
  }

  assert {
    condition     = aws_rds_cluster.this.serverlessv2_scaling_configuration[0].min_capacity == 0.5 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].max_capacity == 256
    error_message = "A mixed cluster needs the serverless limits."
  }

  assert {
    condition     = aws_rds_cluster_endpoint.this["reports"].cluster_endpoint_identifier == "shop-prod-orders-reports" && aws_rds_cluster_endpoint.this["reports"].custom_endpoint_type == "READER" && aws_rds_cluster_endpoint.this["reports"].static_members == toset(["shop-prod-orders-reports"]) && aws_rds_cluster_endpoint.this["reports"].excluded_members == null
    error_message = "An endpoint with members must have only these."
  }

  assert {
    condition     = aws_rds_cluster_endpoint.this["app"].custom_endpoint_type == "ANY" && aws_rds_cluster_endpoint.this["app"].excluded_members == toset(["shop-prod-orders-reports"]) && aws_rds_cluster_endpoint.this["app"].static_members == null && output.custom_endpoints["app"] == "reports.cluster-custom-abc.eu-central-1.rds.amazonaws.com"
    error_message = "An endpoint with excluded must have all others."
  }
}

run "serverless_limits" {
  command   = apply
  state_key = "serverless_limits"

  variables {
    serverless = { min_capacity = 0, max_capacity = 1, pause_after_seconds = 86400 }
    instances  = { for number in range(16) : "i${number}" => {} }
  }

  assert {
    condition     = aws_rds_cluster.this.serverlessv2_scaling_configuration[0].seconds_until_auto_pause == 86400 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].max_capacity == 1 && length(aws_rds_cluster_instance.this) == 16
    error_message = "16 instances and a pause after one day are allowed."
  }
}

run "fixed_only" {
  command   = apply
  state_key = "fixed_only"

  variables {
    instance_class = "db.r8g.large"
  }

  assert {
    condition     = length(aws_rds_cluster.this.serverlessv2_scaling_configuration) == 0
    error_message = "A cluster without serverless instances must not send limits."
  }
}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    name                  = "orders-and-customers"
    cluster_name          = "legacy-orders"
    tags                  = { Team = "orders", Name = "wrong" }
    port                  = 6432
    public_access         = true
    iam_login             = false
    data_api              = true
    backup_retention_days = 35
    backup_window         = "23:45-00:15"
    maintenance_window    = "sun:23:45-mon:00:15"
    deletion_protection   = false
    final_snapshot        = false
    io_optimized          = true
    insights              = "advanced"
    updates               = { auto_minor = false, allow_major = true, immediately = true }
    master_user           = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-central-1:444455556666:secret:orders-AbCdEf", secret_version_id = "11111111-1111-4111-8111-111111111111", password_version = 3 }
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_identifier == "legacy-orders" && aws_db_subnet_group.this.name == "legacy-orders" && aws_rds_cluster_instance.this["a"].identifier == "legacy-orders-a" && aws_rds_cluster.this.tags["Name"] == "shop-prod-orders-and-customers" && aws_rds_cluster.this.tags["Team"] == "orders"
    error_message = "cluster_name must name everything in RDS, and the governance tags must win."
  }

  assert {
    condition     = aws_rds_cluster.this.port == 6432 && aws_rds_cluster_instance.this["a"].publicly_accessible && !aws_rds_cluster.this.iam_database_authentication_enabled && aws_rds_cluster.this.enable_http_endpoint
    error_message = "Port and access must reach AWS."
  }

  assert {
    condition     = aws_rds_cluster.this.backup_retention_period == 35 && aws_rds_cluster.this.preferred_backup_window == "23:45-00:15" && aws_rds_cluster.this.preferred_maintenance_window == "sun:23:45-mon:00:15" && aws_rds_cluster_instance.this["a"].preferred_maintenance_window == "sun:23:45-mon:00:15"
    error_message = "Windows may go over midnight and the end of the week."
  }

  assert {
    condition     = !aws_rds_cluster.this.deletion_protection && aws_rds_cluster.this.skip_final_snapshot && aws_rds_cluster.this.final_snapshot_identifier == null && aws_rds_cluster.this.storage_type == "aurora-iopt1"
    error_message = "Protection can be off, and I/O-Optimized on."
  }

  assert {
    condition     = aws_rds_cluster.this.database_insights_mode == "advanced" && aws_rds_cluster.this.performance_insights_retention_period == 465
    error_message = "advanced needs 465 days."
  }

  assert {
    condition     = !aws_rds_cluster.this.auto_minor_version_upgrade && aws_rds_cluster.this.allow_major_version_upgrade && aws_rds_cluster.this.apply_immediately && aws_rds_cluster_instance.this["a"].apply_immediately && aws_rds_cluster.this.master_password_wo_version == 3
    error_message = "Updates and the password version must reach AWS."
  }
}

run "insights_off" {
  command   = apply
  state_key = "insights_off"

  variables {
    insights = "off"
  }

  assert {
    condition     = !aws_rds_cluster.this.performance_insights_enabled && aws_rds_cluster.this.database_insights_mode == "standard"
    error_message = "off must turn insights off."
  }
}

run "parameters" {
  command   = apply
  state_key = "parameters"

  variables {
    parameters = { "shared_preload_libraries" = "pg_stat_statements,pg_cron", log_min_duration_statement = "500" }
  }

  assert {
    condition     = { for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { log_min_duration_statement = ["500", "immediate"], shared_preload_libraries = ["pg_stat_statements,pg_cron", "pending-reboot"], "rds.force_ssl" = ["1", "pending-reboot"] }
    error_message = "Parameters that need a restart must wait for it."
  }
}

run "iam_users" {
  command   = apply
  state_key = "iam_users"

  variables {
    iam_users = ["orders_app", "reports"]
  }

  assert {
    condition     = jsondecode(output.connect_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "LogInWithIam", Effect = "Allow", Action = "rds-db:connect", Resource = ["arn:aws:rds-db:eu-central-1:111122223333:dbuser:cluster-ABCDEFGHIJKL01234/orders_app", "arn:aws:rds-db:eu-central-1:111122223333:dbuser:cluster-ABCDEFGHIJKL01234/reports"] }] }
    error_message = "The policy must name each user and this cluster only."
  }
}

run "china" {
  command   = apply
  state_key = "china"
  providers = { aws = aws.china }

  variables {
    kms_key_arn         = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    iam_users           = ["app"]
    enhanced_monitoring = { interval_seconds = 60 }
  }

  assert {
    condition     = strcontains(output.connect_policy_json, "arn:aws-cn:rds-db:cn-north-1:111122223333:dbuser:")
    error_message = "Another partition must work."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    instances                = { a = {}, b = {} }
    instance_class           = "db.r8g.large"
    reader_auto_scaling      = { max_readers = 5 }
    endpoints                = { all = {} }
    associated_roles         = { s3Import = "arn:aws:iam::111122223333:role/orders-import", Lambda = "arn:aws:iam::111122223333:role/orders-lambda" }
    activity_stream          = "sync"
    enhanced_monitoring      = { interval_seconds = 15 }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
    logs                     = { create = true, types = ["postgresql", "iam-db-auth-error", "instance"], retention_days = 30 }

    integrations = {
      sales   = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: orders.public.*" }
      reports = { target_arn = "arn:aws:redshift-serverless:eu-central-1:444455556666:namespace/11111111-1111-4111-8111-111111111111", data_filter = "include: orders.*.*" }
    }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts"
      thresholds    = { connections = 500, deadlocks = 1, local_storage = 1000000000, cpu = 70 }
      disabled      = ["memory"]
    }

    alerts = {
      ops     = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts" }
      changes = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-changes", events = ["maintenance", "recovery", "configuration_change"], enabled = false }
    }
  }

  assert {
    condition     = aws_appautoscaling_target.readers[0].resource_id == "cluster:${aws_rds_cluster.this.id}" && aws_appautoscaling_target.readers[0].scalable_dimension == "rds:cluster:ReadReplicaCount" && aws_appautoscaling_target.readers[0].min_capacity == 1 && aws_appautoscaling_target.readers[0].max_capacity == 5
    error_message = "Scaling must start with the readers of the module."
  }

  assert {
    condition     = aws_appautoscaling_policy.readers[0].name == "shop-prod-orders-aurora-readers" && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].target_value == 60 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "RDSReaderAverageCPUUtilization"
    error_message = "Scaling must keep 60 percent CPU by default."
  }

  assert {
    condition     = aws_rds_cluster_role_association.this["s3Import"].feature_name == "s3Import" && aws_rds_cluster_role_association.this["Lambda"].role_arn == "arn:aws:iam::111122223333:role/orders-lambda"
    error_message = "PostgreSQL roles must name their feature."
  }

  assert {
    condition     = aws_rds_cluster_activity_stream.this[0].mode == "sync" && aws_rds_cluster_activity_stream.this[0].kms_key_id == "11111111-1111-4111-8111-111111111111" && aws_rds_cluster_activity_stream.this[0].resource_arn == aws_rds_cluster.this.arn && output.activity_stream_name == "aws-rds-das-cluster-ABCDEFGHIJKL01234"
    error_message = "The activity stream must use your key."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-orders-aurora-monitoring-eu-central-1" && aws_rds_cluster_instance.this["a"].monitoring_interval == 15 && aws_rds_cluster_instance.this["a"].monitoring_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Each instance must send its monitoring data with the role of the module."
  }

  assert {
    condition     = aws_rds_cluster.this.enabled_cloudwatch_logs_exports == toset(["postgresql", "iam-db-auth-error", "instance"]) && module.log_group["postgresql"].name == "/aws/rds/cluster/shop-prod-orders/postgresql" && module.log_group["postgresql"].kms_key_arn == var.kms_key_arn
    error_message = "Each log must have its own encrypted log group."
  }

  assert {
    condition     = aws_rds_integration.this["sales"].integration_name == "shop-prod-orders-sales" && aws_rds_integration.this["sales"].source_arn == aws_rds_cluster.this.arn && aws_rds_integration.this["sales"].data_filter == "include: orders.public.*" && aws_rds_integration.this["sales"].kms_key_id == var.kms_key_arn && aws_rds_integration.this["sales"].additional_encryption_context == tomap({ aurora-cluster = "shop-prod-orders" }) && aws_rds_integration.this["reports"].target_arn == "arn:aws:redshift-serverless:eu-central-1:444455556666:namespace/11111111-1111-4111-8111-111111111111"
    error_message = "Each integration must have its target, filter and key."
  }

  assert {
    condition     = { for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.name => parameter.value } == { "aurora.enhanced_logical_replication" = "1", "aurora.logical_replication_backup" = "0", "aurora.logical_replication_globaldb" = "0", "rds.force_ssl" = "1", "rds.logical_replication" = "1" }
    error_message = "Integrations must bring the parameters that AWS needs."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["connections", "cpu", "deadlocks", "local_storage", "reader_lag", "transaction_ids"])
    error_message = "All alarms that fit must exist, without the disabled one."
  }

  assert {
    condition = { for key, alarm in local.alarms : key => [alarm.metric_name, alarm.statistic, alarm.comparison_operator, alarm.threshold, alarm.period, alarm.evaluation_periods] } == {
      connections     = ["DatabaseConnections", "Maximum", "GreaterThanThreshold", 500, 300, 3]
      cpu             = ["CPUUtilization", "Maximum", "GreaterThanThreshold", 70, 300, 3]
      deadlocks       = ["Deadlocks", "Maximum", "GreaterThanThreshold", 1, 300, 3]
      local_storage   = ["FreeLocalStorage", "Minimum", "LessThanThreshold", 1000000000, 300, 3]
      reader_lag      = ["AuroraReplicaLagMaximum", "Maximum", "GreaterThanThreshold", 1000, 300, 3]
      transaction_ids = ["MaximumUsedTransactionIDs", "Maximum", "GreaterThanThreshold", 1000000000, 300, 3]
    } && alltrue([for alarm in values(local.alarms) : alarm.dimensions == { DBClusterIdentifier = "shop-prod-orders" } && alarm.namespace == "AWS/RDS"])
    error_message = "Every alarm must have its metric, threshold and this cluster."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["ops"].name == "shop-prod-orders-aurora-ops" && aws_cloudwatch_event_rule.alert["ops"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["changes"].state == "DISABLED" && aws_cloudwatch_event_target.alert["ops"].arn == "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts"
    error_message = "Each alert must be a rule to its topic."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern) == { source = ["aws.rds"], detail-type = ["RDS DB Cluster Event", "RDS DB Instance Event"], detail = { SourceIdentifier = ["shop-prod-orders", "shop-prod-orders-a", "shop-prod-orders-b"], EventCategories = ["availability", "deletion", "failover", "global failover", "failure", "low storage"] } }
    error_message = "An alert must name only this cluster and its instances."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern).detail.EventCategories == ["configuration change", "maintenance", "security patching", "recovery"]
    error_message = "Each event must become its categories."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  variables {
    instance_class = "db.r8g.large"
  }

  assert {
    condition     = length(aws_appautoscaling_target.readers) == 0 && length(aws_appautoscaling_policy.readers) == 0 && length(aws_rds_cluster_endpoint.this) == 0 && length(aws_rds_cluster_role_association.this) == 0 && length(aws_rds_cluster_activity_stream.this) == 0 && length(aws_rds_integration.this) == 0 && length(module.log_group) == 0 && length(module.role) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0
    error_message = "Turning everything off must remove it."
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_resource_id == run.options_on.resource_id && terraform_data.created.id == split("-final-", aws_rds_cluster.this.final_snapshot_identifier)[1] || startswith(terraform_data.created.id, split("-final-", aws_rds_cluster.this.final_snapshot_identifier)[1])
    error_message = "The cluster must stay the same."
  }
}

run "second_instance" {
  command = plan

  variables {
    instances = { a = {}, b = {} }
    alarms    = { create = true }
  }

  assert {
    condition     = toset(keys(aws_rds_cluster_instance.this)) == toset(["a", "b"]) && contains(keys(local.alarms), "reader_lag")
    error_message = "A second entry must add a reader, with its lag alarm."
  }
}

run "scaling_limits" {
  command   = apply
  state_key = "scaling_limits"

  variables {
    instance_class      = "db.r8g.large"
    instances           = { a = {}, b = {}, c = {} }
    reader_auto_scaling = { max_readers = 15, cpu_percent = 100 }
  }

  assert {
    condition     = aws_appautoscaling_target.readers[0].min_capacity == 2 && aws_appautoscaling_target.readers[0].max_capacity == 15 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].target_value == 100
    error_message = "The readers of the module are the smallest number."
  }
}

run "own_monitoring_role" {
  command   = apply
  state_key = "own_monitoring_role"

  variables {
    enhanced_monitoring = { interval_seconds = 60 }
    role                = { arn = "arn:aws:iam::111122223333:role/rds-monitoring" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_rds_cluster_instance.this["a"].monitoring_role_arn == "arn:aws:iam::111122223333:role/rds-monitoring" && aws_rds_cluster_instance.this["a"].monitoring_interval == 60
    error_message = "Your own role must be used as it is."
  }
}

run "mysql_integration" {
  command   = apply
  state_key = "mysql_integration"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      engine_version_actual = "8.0.mysql_aurora.3.10.0"
    }
  }

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    integrations   = { sales = { target_arn = "arn:aws:glue:eu-central-1:111122223333:catalog/sales" } }
  }

  assert {
    condition     = { for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.name => parameter.value } == { aurora_enhanced_binlog = "1", binlog_backup = "0", binlog_format = "ROW", binlog_replication_globaldb = "0", binlog_row_image = "full", binlog_row_metadata = "full", require_secure_transport = "ON" } && aws_rds_integration.this["sales"].data_filter == "include: *.*"
    error_message = "Without a filter MySQL sends all tables, and MySQL needs the enhanced binlog for zero-ETL."
  }
}

run "from_snapshot" {
  command   = apply
  state_key = "restore"

  variables {
    restore     = { snapshot_id = "rds:shop-prod-orders-2026-12-01-02-00" }
    master_user = null
  }

  assert {
    condition     = aws_rds_cluster.this.snapshot_identifier == "rds:shop-prod-orders-2026-12-01-02-00" && length(aws_rds_cluster.this.restore_to_point_in_time) == 0 && aws_rds_cluster.this.master_password_wo_version == null && length(ephemeral.aws_secretsmanager_secret_version.master) == 0
    error_message = "A restored cluster can keep its user and password."
  }
}

run "restore_is_ignored_later" {
  command   = apply
  state_key = "restore"

  variables {
    restore     = { source_cluster_id = "other" }
    master_user = null
  }

  assert {
    condition     = aws_rds_cluster.this.snapshot_identifier == "rds:shop-prod-orders-2026-12-01-02-00" && length(aws_rds_cluster.this.restore_to_point_in_time) == 0
    error_message = "Another restore must not touch the running cluster."
  }
}

run "from_a_time" {
  command   = apply
  state_key = "from_a_time"

  variables {
    restore = { source_cluster_id = "shop-prod-orders-old", time = "2026-12-01T10:30:00Z" }
  }

  assert {
    condition     = aws_rds_cluster.this.restore_to_point_in_time[0].source_cluster_identifier == "shop-prod-orders-old" && aws_rds_cluster.this.restore_to_point_in_time[0].restore_to_time == "2026-12-01T10:30:00Z" && aws_rds_cluster.this.restore_to_point_in_time[0].restore_type == "full-copy" && aws_rds_cluster.this.restore_to_point_in_time[0].use_latest_restorable_time == null && aws_rds_cluster.this.master_password_wo_version == 1
    error_message = "A restore to a time must be a full copy, with a new password."
  }
}

run "clone" {
  command   = apply
  state_key = "clone"

  variables {
    restore = { source_cluster_id = "arn:aws:rds:eu-central-1:444455556666:cluster:shop-prod-orders", clone = true }
  }

  assert {
    condition     = aws_rds_cluster.this.restore_to_point_in_time[0].restore_type == "copy-on-write" && aws_rds_cluster.this.restore_to_point_in_time[0].use_latest_restorable_time
    error_message = "A clone must share the storage and take the newest data."
  }
}

run "global_first" {
  command   = apply
  state_key = "global"

  variables {
    instance_class = "db.r8g.large"
    global         = { create = true, write_forwarding = true }
    alarms         = { create = true }
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].global_cluster_identifier == "shop-prod-orders-global" && aws_rds_global_cluster.this[0].engine == "aurora-postgresql" && aws_rds_global_cluster.this[0].engine_version == "17.7" && aws_rds_global_cluster.this[0].storage_encrypted && aws_rds_global_cluster.this[0].deletion_protection && !aws_rds_global_cluster.this[0].force_destroy && aws_rds_global_cluster.this[0].engine_lifecycle_support == "open-source-rds-extended-support-disabled"
    error_message = "The global database must be encrypted and protected."
  }

  assert {
    condition     = aws_rds_cluster.this.global_cluster_identifier == aws_rds_global_cluster.this[0].id && aws_rds_cluster.this.enable_global_write_forwarding && aws_rds_cluster.this.master_username == "root1" && aws_rds_cluster.this.source_region == null && aws_rds_cluster.this.engine_version == "17.7"
    error_message = "The first cluster must join its own global database and keep its user."
  }

  assert {
    condition     = output.global_id == aws_rds_global_cluster.this[0].id && output.global_endpoint == "shop-prod-orders-global.global-abc.global.rds.amazonaws.com" && contains(keys(output.alarm_arns), "global_lag") && strcontains(local.alarms["global_lag"].metric_queries["lag"].expression, "DBClusterIdentifier = 'shop-prod-orders'")
    error_message = "The outputs must name the global database, and the lag has an alarm."
  }
}

run "global_again" {
  command   = plan
  state_key = "global"

  override_data {
    target = data.aws_rds_clusters.existing
    values = { cluster_identifiers = ["shop-prod-orders"] }
  }

  variables {
    instance_class = "db.r8g.large"
    global         = { create = true, write_forwarding = true }
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].source_db_cluster_identifier != "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders" && aws_rds_global_cluster.this[0].storage_encrypted
    error_message = "The next plan sees the cluster and must not make the global database again."
  }
}

run "global_upgrade" {
  command   = apply
  state_key = "global"

  variables {
    instance_class = "db.r8g.large"
    engine_version = "17.9"
    global         = { create = true, write_forwarding = true }
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].engine_version == "17.9" && aws_rds_cluster.this.engine_version == "17.7"
    error_message = "Only the global database must get the new version, and it upgrades all clusters."
  }
}

run "global_off" {
  command   = apply
  state_key = "global"

  variables {
    instance_class = "db.r8g.large"
    engine_version = "17.9"
  }

  assert {
    condition     = length(aws_rds_global_cluster.this) == 0 && aws_rds_cluster.this.engine_version == "17.9" && output.global_id == null
    error_message = "Without global, the cluster stands alone and manages its version again."
  }
}

run "global_from_a_running_cluster" {
  command   = apply
  state_key = "global_from_a_running_cluster"

  override_data {
    target = data.aws_rds_clusters.existing
    values = { cluster_identifiers = ["shop-prod-orders", "other"] }
  }

  variables {
    global              = { create = true }
    deletion_protection = false
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].source_db_cluster_identifier == "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders" && aws_rds_global_cluster.this[0].global_cluster_identifier == "shop-prod-orders-global" && aws_rds_global_cluster.this[0].force_destroy && !aws_rds_global_cluster.this[0].deletion_protection
    error_message = "A cluster that is there must become the primary, not an empty global database."
  }
}

run "global_mysql" {
  command   = apply
  state_key = "global_mysql"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      engine_version_actual = "8.0.mysql_aurora.3.10.0"
    }
  }

  override_resource {
    target = aws_rds_global_cluster.this
    values = { engine_version_actual = "8.0.mysql_aurora.3.10.0" }
  }

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    global         = { create = true }
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].engine == "aurora-mysql" && aws_rds_global_cluster.this[0].engine_version == "8.0.mysql_aurora.3.10.0"
    error_message = "MySQL can be global too."
  }
}

run "global_second" {
  command   = apply
  state_key = "second"

  variables {
    instance_class = "db.r8g.large"
    cluster_name   = "shop-prod-orders-frankfurt"
    master_user    = null
    global         = { id = "shop-prod-orders-global", primary_region = "eu-west-1" }
  }

  assert {
    condition     = length(aws_rds_global_cluster.this) == 0 && aws_rds_cluster.this.global_cluster_identifier == "shop-prod-orders-global" && aws_rds_cluster.this.source_region == "eu-west-1" && aws_rds_cluster.this.master_password_wo_version == null && aws_rds_cluster.this.kms_key_id == var.kms_key_arn && length(aws_rds_cluster_instance.this) == 1 && !aws_rds_cluster.this.enable_global_write_forwarding
    error_message = "The second cluster must join without a user, with its own key."
  }

  assert {
    condition     = length(ephemeral.aws_secretsmanager_secret_version.master) == 0 && output.global_id == "shop-prod-orders-global" && output.global_endpoint == null
    error_message = "The second cluster reads no secret."
  }
}

run "global_second_after_failover" {
  command   = plan
  state_key = "second"

  variables {
    instance_class = "db.r8g.large"
    cluster_name   = "shop-prod-orders-frankfurt"
    master_user    = null
    global         = { id = "shop-prod-orders-global", primary_region = "us-east-1" }
  }

  assert {
    condition     = aws_rds_cluster.this.global_cluster_identifier == "shop-prod-orders-global" && aws_rds_cluster.this.source_region == "eu-west-1"
    error_message = "Another primary Region must not replace the cluster."
  }
}

run "made" {
  command   = apply
  state_key = "made"

  assert {
    condition     = aws_rds_cluster.this.engine == "aurora-postgresql"
    error_message = "The cluster must exist for the next runs."
  }
}

run "refused_new_name" {
  command   = plan
  state_key = "made"

  variables {
    name = "customers"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_new_engine" {
  command   = plan
  state_key = "made"

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_new_database" {
  command   = plan
  state_key = "made"

  variables {
    database_name = "customers"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_new_user" {
  command   = plan
  state_key = "made"

  variables {
    master_user = { name = "other", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-orders-AbCdEf" }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_new_encryption" {
  command   = plan
  state_key = "made"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_new_key" {
  command   = plan
  state_key = "made"

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_major_version" {
  command   = plan
  state_key = "made"

  variables {
    engine_version = "18.3"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "minor_version_and_password" {
  command   = apply
  state_key = "made"

  variables {
    engine_version = "17.9"
    master_user    = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-orders-AbCdEf", password_version = 2 }
  }

  assert {
    condition     = aws_rds_cluster.this.engine_version == "17.9" && aws_rds_cluster.this.master_password_wo_version == 2 && aws_rds_cluster_parameter_group.this.name == "shop-prod-orders-aurora-postgresql17"
    error_message = "A minor version and a new password must change the cluster in place."
  }
}

run "major_version_allowed" {
  command   = apply
  state_key = "made"

  variables {
    engine_version = "18.3"
    updates        = { allow_major = true, immediately = true }
  }

  assert {
    condition     = aws_rds_cluster.this.engine_version == "18.3" && aws_rds_cluster.this.allow_major_version_upgrade && aws_rds_cluster_parameter_group.this.family == "aurora-postgresql18" && aws_rds_cluster.this.db_cluster_parameter_group_name == "shop-prod-orders-aurora-postgresql18"
    error_message = "A major version must bring its own parameter group."
  }
}

run "global_made" {
  command   = apply
  state_key = "global_made"

  variables {
    global = { create = true }
  }

  assert {
    condition     = length(aws_rds_global_cluster.this) == 1
    error_message = "The global database must exist for the next runs."
  }
}

run "refused_global_name" {
  command   = plan
  state_key = "global_made"

  variables {
    cluster_name = "other"
    global       = { create = true }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_global_major_version" {
  command   = plan
  state_key = "global_made"

  variables {
    engine_version = "18.3"
    global         = { create = true }
  }

  expect_failures = [aws_rds_global_cluster.this[0]]
}

run "refused_global_older_version" {
  command   = plan
  state_key = "global_made"

  variables {
    engine_version = "17.6"
    global         = { create = true }
  }

  expect_failures = [aws_rds_global_cluster.this[0]]
}

run "newer_global_version_sorts_as_a_number" {
  command   = plan
  state_key = "global_made"

  variables {
    engine_version = "17.10"
    global         = { create = true }
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].engine_version == "17.10"
    error_message = "17.10 is newer than 17.7."
  }
}

run "refused_same_region" {
  command = plan

  variables {
    master_user = null
    global      = { id = "shop-prod-orders-global", primary_region = "eu-central-1" }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_long_label" {
  command = plan

  variables {
    cluster_name = "a23456789012345678901234567890123456789012345678901234567890123"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "longest_names" {
  command   = apply
  state_key = "longest_names"

  variables {
    cluster_name = "a234567890123456789012345678901234567890123456789012345678901"
  }

  assert {
    condition     = length(aws_rds_cluster_instance.this["a"].identifier) == 63
    error_message = "61 characters and a label of one still fit."
  }
}

run "refused_integration_region" {
  command = plan

  variables {
    integrations = { sales = { target_arn = "arn:aws:redshift:eu-west-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: orders.public.*" } }
  }

  expect_failures = [aws_rds_integration.this]
}

run "refused_password_with_space" {
  command   = plan
  providers = { aws = aws.password_with_space }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refused_secret_without_password" {
  command   = plan
  providers = { aws = aws.secret_without_password }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refused_password_with_slash" {
  command   = plan
  providers = { aws = aws.password_with_slash }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "plain_password" {
  command   = plan
  providers = { aws = aws.plain_password }

  assert {
    condition     = aws_rds_cluster.this.master_password_wo_version == 1
    error_message = "A secret with only the password must work."
  }
}

run "refused_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = false
      key_state      = "Disabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refused_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refused_asymmetric_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refused_signing_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refused_key_of_another_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "444455556666"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refused_key_of_another_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "stream_made" {
  command   = apply
  state_key = "stream"

  variables {
    instance_class  = "db.r8g.large"
    activity_stream = "async"
  }

  assert {
    condition     = aws_rds_cluster_activity_stream.this[0].mode == "async"
    error_message = "The stream must exist for the next run."
  }
}

run "stream_keeps_its_key" {
  command   = plan
  state_key = "stream"

  override_data {
    target = data.aws_kms_key.this
    values = {
      id             = "22222222-2222-4222-8222-222222222222"
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  variables {
    instance_class  = "db.r8g.large"
    activity_stream = "async"
  }

  assert {
    condition     = aws_rds_cluster_activity_stream.this[0].kms_key_id == "11111111-1111-4111-8111-111111111111"
    error_message = "Another key must not stop the stream, because that restarts the cluster."
  }
}

run "member_made" {
  command   = apply
  state_key = "detached"

  override_resource {
    target = aws_rds_global_cluster.this
    values = { id = "", engine_version_actual = "17.7" }
  }

  variables {
    global = { create = true }
  }

  assert {
    condition     = aws_rds_cluster.this.global_cluster_identifier == ""
    error_message = "The cluster must be in no global database for the next run."
  }
}

run "warns_about_a_detached_member" {
  command   = plan
  state_key = "detached"

  override_data {
    target = data.aws_rds_clusters.existing
    values = { cluster_identifiers = ["shop-prod-orders"] }
  }

  variables {
    master_user = null
    global      = { id = "shop-prod-orders-global", primary_region = "eu-west-1" }
  }

  expect_failures = [check.global_member]
}

run "versions_that_pause" {
  command = plan

  variables {
    engine_version = "16.3"
  }

  assert {
    condition     = aws_rds_cluster.this.serverlessv2_scaling_configuration[0].min_capacity == 0
    error_message = "16.3 is the first 16 that can pause."
  }
}

run "old_version_without_pause" {
  command = plan

  variables {
    engine_version = "16.2"
    serverless     = { min_capacity = 0.5 }
  }

  assert {
    condition     = aws_rds_cluster.this.serverlessv2_scaling_configuration[0].min_capacity == 0.5
    error_message = "An older version works without the pause."
  }
}

run "old_version_with_fixed_instances" {
  command = plan

  variables {
    engine_version = "15.2"
    instance_class = "db.r8g.large"
  }

  assert {
    condition     = length(aws_rds_cluster.this.serverlessv2_scaling_configuration) == 0
    error_message = "An older version works with fixed instances."
  }
}

run "newest_tls_only" {
  command = plan

  variables {
    parameters = { ssl_min_protocol_version = "TLSv1.3" }
  }

  assert {
    condition     = contains([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.value], "TLSv1.3")
    error_message = "TLS 1.3 only must be possible."
  }
}

run "longest_global_name" {
  command = plan

  variables {
    cluster_name = "a2345678901234567890123456789012345678901234567890123456"
    global       = { create = true }
  }

  assert {
    condition     = length(aws_rds_global_cluster.this[0].global_cluster_identifier) == 63
    error_message = "56 characters still fit."
  }
}

run "limitless_minimal" {
  command   = apply
  state_key = "limitless"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11-limitless"
    }
  }

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 16 }
    iam_users      = ["orders_app"]
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_scalability_type == "limitless" && aws_rds_cluster.this.engine_mode == "" && aws_rds_cluster.this.engine_version == "16.11-limitless" && aws_rds_cluster.this.storage_type == "aurora-iopt1" && length(aws_rds_cluster.this.serverlessv2_scaling_configuration) == 0 && length(aws_rds_cluster_instance.this) == 0
    error_message = "The cluster must be limitless, I/O-Optimized and without own instances."
  }

  assert {
    condition     = aws_rds_cluster.this.database_insights_mode == "standard" && aws_rds_cluster.this.performance_insights_enabled && aws_rds_cluster.this.performance_insights_retention_period == 31 && aws_rds_cluster.this.monitoring_interval == 60 && aws_rds_cluster.this.monitoring_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(module.role) == 1
    error_message = "The module must turn on the insights and the monitoring that AWS needs."
  }

  assert {
    condition     = aws_rds_cluster.this.enabled_cloudwatch_logs_exports == toset(["postgresql"]) && module.log_group["postgresql"].name == "/aws/rds/cluster/shop-prod-orders/postgresql" && module.log_group["shards"].name == "/aws/rds/cluster/shop-prod-orders/shop-prod-orders/postgresql" && module.log_group["shards"].kms_key_arn == var.kms_key_arn
    error_message = "Both log groups must exist with your key before AWS writes to them."
  }

  assert {
    condition     = aws_rds_shard_group.this[0].db_shard_group_identifier == "shop-prod-orders" && aws_rds_shard_group.this[0].db_cluster_identifier == aws_rds_cluster.this.id && aws_rds_shard_group.this[0].min_acu == 16 && aws_rds_shard_group.this[0].max_acu == 16 && aws_rds_shard_group.this[0].compute_redundancy == 0 && !aws_rds_shard_group.this[0].publicly_accessible && aws_rds_shard_group.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "The shard group must be private, small and without copies."
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.family == "aurora-postgresql16" && aws_rds_cluster_parameter_group.this.name == "shop-prod-orders-aurora-postgresql16"
    error_message = "A Limitless Database has the usual family of its major version."
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection && !aws_rds_cluster.this.skip_final_snapshot && aws_rds_cluster.this.storage_encrypted && output.endpoint == "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com" && output.reader_endpoint == null && strcontains(output.connect_policy_json, "dbuser:cluster-ABCDEFGHIJKL01234/orders_app")
    error_message = "Protection stays on, and apps use the address of the cluster."
  }
}

run "limitless_changes" {
  command   = apply
  state_key = "limitless"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11-limitless"
    }
  }

  variables {
    engine_version      = "16.11-limitless"
    limitless           = { min_capacity = 100, max_capacity = 6144, standby_copies = 2 }
    insights            = "advanced"
    enhanced_monitoring = { interval_seconds = 5 }
    io_optimized        = true
    associated_roles    = { s3Import = "arn:aws:iam::111122223333:role/orders-import" }
    logs                = { create = true, types = ["postgresql", "iam-db-auth-error"], retention_days = 30 }
    alarms              = { create = true }
    alerts              = { ops = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts" } }
  }

  assert {
    condition     = aws_rds_shard_group.this[0].min_acu == 100 && aws_rds_shard_group.this[0].max_acu == 6144 && aws_rds_shard_group.this[0].compute_redundancy == 2
    error_message = "Capacity and copies must change in place."
  }

  assert {
    condition     = aws_rds_cluster.this.performance_insights_retention_period == 465 && aws_rds_cluster.this.monitoring_interval == 5 && aws_rds_cluster.this.enabled_cloudwatch_logs_exports == toset(["postgresql", "iam-db-auth-error"]) && toset(keys(module.log_group)) == toset(["iam-db-auth-error", "postgresql", "shards"]) && aws_rds_cluster.this.cluster_resource_id == run.limitless_minimal.resource_id
    error_message = "Your own values that AWS takes must win."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["capacity", "cpu", "memory", "reader_lag", "transaction_ids"]) && local.alarms["capacity"].metric_name == "DBShardGroupACUUtilization" && alltrue([for alarm in values(local.alarms) : alarm.dimensions == { DBShardGroupIdentifier = "shop-prod-orders" }])
    error_message = "The alarms must look at the shard group."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern) == { source = ["aws.rds"], detail = { SourceIdentifier = ["shop-prod-orders"], EventCategories = ["availability", "deletion", "failover", "global failover", "failure", "low storage"] } }
    error_message = "Alerts must take the events of the cluster and the shard group."
  }
}

run "limitless_public" {
  command   = apply
  state_key = "limitless_public"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11-limitless"
    }
  }

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    public_access  = true
    alarms         = { create = true }
  }

  assert {
    condition     = aws_rds_shard_group.this[0].publicly_accessible && !contains(keys(output.alarm_arns), "reader_lag")
    error_message = "public_access must reach the shard group, and without copies there is no lag."
  }
}

run "refused_limitless_other_public_access" {
  command   = plan
  state_key = "limitless_public"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11-limitless"
    }
  }

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
  }

  expect_failures = [aws_rds_shard_group.this[0]]
}

run "refused_limitless_off" {
  command   = plan
  state_key = "limitless_public"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11-limitless"
    }
  }

  variables {
    engine_version = "16.11"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "limitless_not_yet" {
  command   = apply
  state_key = "not_limitless"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11"
    }
  }

  variables {
    engine_version = "16.11"
  }

  assert {
    condition     = length(aws_rds_shard_group.this) == 0
    error_message = "A normal cluster has no shard group."
  }
}

run "refused_limitless_later" {
  command   = plan
  state_key = "not_limitless"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      endpoint              = "shop-prod-orders.cluster-abc.eu-central-1.rds.amazonaws.com"
      engine_version_actual = "16.11-limitless"
    }
  }

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_activity_stream" {
  command = plan

  variables {
    engine_version  = "16.11-limitless"
    limitless       = { max_capacity = 32 }
    activity_stream = "async"
    instance_class  = "db.r8g.large"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_lambda" {
  command = plan

  variables {
    engine_version   = "16.11-limitless"
    limitless        = { max_capacity = 32 }
    associated_roles = { Lambda = "arn:aws:iam::111122223333:role/x" }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_data_api" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    data_api       = true
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_endpoints" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    endpoints      = { all = {} }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_no_monitoring" {
  command = plan

  variables {
    engine_version      = "16.11-limitless"
    limitless           = { max_capacity = 32 }
    enhanced_monitoring = { interval_seconds = 0 }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_global" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    global         = { create = true }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_no_insights" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    insights       = "off"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_instance_class" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    instance_class = "db.r8g.large"
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_instances" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    instances      = { a = {} }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_integrations" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    integrations   = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x", data_filter = "include: a.b.*" } }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_standard_storage" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    io_optimized   = false
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_no_logs" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    logs           = { create = false }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_other_logs" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    logs           = { types = ["instance"] }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_proxy" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    iam_users      = ["app"]
    proxy          = {}
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_scaling" {
  command = plan

  variables {
    engine_version      = "16.11-limitless"
    limitless           = { max_capacity = 32 }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 2 }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_restore" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    restore        = { snapshot_id = "s" }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_clone" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    restore        = { source_cluster_id = "s", clone = true }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_serverless" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    serverless     = {}
  }

  expect_failures = [aws_rds_cluster.this]
}

run "refused_limitless_with_major_version" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 32 }
    updates        = { allow_major = true, immediately = true }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "proxy_minimal" {
  command   = apply
  state_key = "proxy"

  variables {
    instance_class = "db.r8g.large"
    iam_users      = ["orders_app"]
    proxy          = {}
  }

  assert {
    condition     = output.proxy.id == "shop-prod-orders" && output.proxy.port == 5432 && output.proxy.resource_id == "prx-0123456789abcdef0" && output.proxy.arn == "arn:aws:rds:eu-central-1:111122223333:db-proxy:prx-0123456789abcdef0" && output.proxy.endpoint == "shop-prod-orders.proxy-abc.eu-central-1.rds.amazonaws.com"
    error_message = "The proxy must have the name of the cluster and the port of the engine."
  }

  assert {
    condition     = jsondecode(output.proxy.user_connect_policy_json["orders_app"]).Statement[0].Resource == ["arn:aws:rds-db:eu-central-1:111122223333:dbuser:prx-0123456789abcdef0/orders_app"] && jsondecode(output.proxy.connect_policy_json).Statement[0].Resource == ["arn:aws:rds-db:eu-central-1:111122223333:dbuser:prx-0123456789abcdef0/orders_app"]
    error_message = "The users of the database must be the users of the proxy."
  }

  assert {
    condition     = output.proxy.role_arn == "arn:aws:iam::111122223333:role/mocked" && length(output.proxy.endpoints) == 0 && length(output.proxy.alarm_arns) == 0 && length(module.role) == 0
    error_message = "The proxy must have its own role, and nothing more."
  }
}

run "proxy_every_field" {
  command   = apply
  state_key = "proxy"

  variables {
    instances      = { a = {}, b = {} }
    instance_class = "db.r8g.large"
    engine_version = "17.7"
    iam_users      = ["orders_app"]

    proxy = {
      name                        = "orders-pool"
      iam_users                   = ["reports"]
      secrets                     = { billing = { arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:billing-AbCdEf", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", iam_login = false } }
      subnet_ids                  = ["subnet-0a1b2c3d4e5f60004", "subnet-0a1b2c3d4e5f60005"]
      security_group_ids          = ["sg-0a1b2c3d4e5f60002"]
      managed_policy_arns         = ["arn:aws:iam::111122223333:policy/company-baseline"]
      permissions_boundary_arn    = "arn:aws:iam::111122223333:policy/company-boundary"
      endpoints                   = { reader = {}, writer = { role = "read_write" } }
      pool                        = { max_connections_percent = 60, max_idle_connections_percent = 20, borrow_timeout_seconds = 30, init_query = "SELECT 1" }
      idle_client_timeout_seconds = 600
      logs                        = { retention_days = 14 }
      alarms                      = { create = true, sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts", disabled = ["availability"], thresholds = { pinned = 20 } }
      alerts                      = { ops = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts" } }
    }
  }

  assert {
    condition     = output.proxy.id == "orders-pool" && toset(keys(output.proxy.endpoints)) == toset(["reader", "writer"]) && toset(keys(output.proxy.user_connect_policy_json)) == toset(["reports"])
    error_message = "Endpoints and own users must reach the proxy."
  }

  assert {
    condition     = toset(keys(output.proxy.alarm_arns)) == toset(["connect_failures", "connections", "login_failures", "pinned"])
    error_message = "Alarms of the proxy must follow its own input."
  }
}

run "proxy_off" {
  command   = apply
  state_key = "proxy"

  variables {
    instance_class = "db.r8g.large"
    iam_users      = ["orders_app"]
  }

  assert {
    condition     = output.proxy == null && length(module.proxy) == 0 && aws_rds_cluster.this.cluster_resource_id == run.proxy_minimal.resource_id
    error_message = "Without proxy, only the proxy must go."
  }
}

run "proxy_with_own_role" {
  command   = apply
  state_key = "proxy_with_own_role"

  variables {
    instance_class = "db.r8g.large"
    iam_users      = ["orders_app"]
    proxy          = { role = { arn = "arn:aws:iam::111122223333:role/orders-proxy" } }
  }

  assert {
    condition     = output.proxy.role_arn == "arn:aws:iam::111122223333:role/orders-proxy"
    error_message = "Your own role must be used as it is."
  }
}

run "proxy_with_passwords_only" {
  command   = apply
  state_key = "proxy_with_passwords_only"

  override_resource {
    target = aws_rds_cluster.this
    values = {
      id                    = "shop-prod-orders"
      arn                   = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-orders"
      cluster_resource_id   = "cluster-ABCDEFGHIJKL01234"
      engine_version_actual = "8.0.mysql_aurora.3.10.0"
    }
  }

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    instance_class = "db.r8g.large"
    iam_login      = false
    encryption     = "aws_key"
    kms_key_arn    = null
    proxy          = { secrets = { orders_app = { arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:orders-AbCdEf" } } }
  }

  assert {
    condition     = output.proxy.port == 3306 && one(keys(output.proxy.user_connect_policy_json)) == "orders_app"
    error_message = "A proxy with secrets must work without IAM login in the database."
  }
}

run "proxy_nulls" {
  command   = apply
  state_key = "proxy_nulls"

  variables {
    instance_class = "db.r8g.large"
    iam_users      = ["orders_app"]
    proxy = {
      name      = null, iam_users = null, secrets = null, subnet_ids = null, security_group_ids = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null
      endpoints = null, pool = null, idle_client_timeout_seconds = null, logs = null, alarms = null, alerts = null
    }
  }

  assert {
    condition     = output.proxy.id == "shop-prod-orders" && length(output.proxy.endpoints) == 0
    error_message = "null fields must use the defaults."
  }
}

run "proxy_in_second_region" {
  command   = apply
  state_key = "proxy_in_second_region"

  variables {
    instance_class = "db.r8g.large"
    cluster_name   = "shop-prod-orders-frankfurt"
    master_user    = null
    iam_users      = ["orders_app"]
    global         = { id = "shop-prod-orders-global", primary_region = "eu-west-1" }
    proxy          = { endpoints = { reader = {} } }
    instances      = { a = {} }
  }

  assert {
    condition     = one(keys(output.proxy.endpoints)) == "reader"
    error_message = "A second cluster with one instance can serve reads."
  }
}

run "proxy_warns_about_the_pause" {
  command   = apply
  state_key = "proxy_warns_about_the_pause"

  variables {
    iam_users = ["orders_app"]
    proxy     = {}
  }

  expect_failures = [check.proxy_keeps_awake]
}

run "proxy_with_serverless" {
  command   = apply
  state_key = "proxy_with_serverless"

  variables {
    iam_users  = ["orders_app"]
    serverless = { min_capacity = 0.5 }
    proxy      = {}
  }

  assert {
    condition     = output.proxy.port == 5432
    error_message = "Serverless instances that never pause work without a warning."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "wrong_long_name" {
  command = plan

  variables {
    name         = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    cluster_name = "shop"
  }

  expect_failures = [var.name]
}

run "wrong_cluster_name" {
  command = plan

  variables {
    cluster_name = "shop--orders"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_with_a_digit_first" {
  command = plan

  variables {
    application = "1shop"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_too_long" {
  command = plan

  variables {
    cluster_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_too_many_tags" {
  command = plan

  variables {
    tags = { for number in range(47) : "t${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_aws_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_engine" {
  command = plan

  variables {
    engine = "aurora"
  }

  expect_failures = [var.engine]
}

run "wrong_postgres_too_old" {
  command = plan

  variables {
    engine_version = "14.20"
  }

  expect_failures = [var.engine_version]
}

run "wrong_postgres_without_minor" {
  command = plan

  variables {
    engine_version = "17"
  }

  expect_failures = [var.engine_version]
}

run "wrong_mysql_version_for_postgres" {
  command = plan

  variables {
    engine_version = "8.0.mysql_aurora.3.10.0"
  }

  expect_failures = [var.engine_version]
}

run "wrong_mysql_57" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "5.7.mysql_aurora.2.12.5"
  }

  expect_failures = [var.engine_version]
}

run "wrong_class" {
  command = plan

  variables {
    instance_class = "db.m6g.large"
  }

  expect_failures = [var.instance_class]
}

run "wrong_old_class" {
  command = plan

  variables {
    instance_class = "db.r4.large"
  }

  expect_failures = [var.instance_class]
}

run "wrong_class_of_one_instance" {
  command = plan

  variables {
    instances = { a = { instance_class = "db.t2.small" } }
  }

  expect_failures = [var.instance_class]
}

run "wrong_no_instances" {
  command = plan

  variables {
    instances = {}
  }

  expect_failures = [var.instances]
}

run "wrong_too_many_instances" {
  command = plan

  variables {
    instances = { for number in range(17) : "i${number}" => {} }
  }

  expect_failures = [var.instances]
}

run "wrong_instance_label" {
  command = plan

  variables {
    instances = { A = {} }
  }

  expect_failures = [var.instances]
}

run "wrong_null_instance" {
  command = plan

  variables {
    instances = { a = null }
  }

  expect_failures = [var.instances]
}

run "wrong_tier" {
  command = plan

  variables {
    instances = { a = { promotion_tier = 16 } }
  }

  expect_failures = [var.instances]
}

run "wrong_zone" {
  command = plan

  variables {
    instances = { a = { availability_zone = "eu-central-1" } }
  }

  expect_failures = [var.instances]
}

run "wrong_serverless_without_instance" {
  command = plan

  variables {
    instance_class = "db.r8g.large"
    serverless     = {}
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_min_above_max" {
  command = plan

  variables {
    serverless = { min_capacity = 5 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_max_too_large" {
  command = plan

  variables {
    serverless = { max_capacity = 256.5 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_max_too_small" {
  command = plan

  variables {
    serverless = { max_capacity = 0.5 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_step" {
  command = plan

  variables {
    serverless = { min_capacity = 0.7 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_pause_without_zero" {
  command = plan

  variables {
    serverless = { min_capacity = 1, pause_after_seconds = 300 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_pause_too_short" {
  command = plan

  variables {
    serverless = { pause_after_seconds = 299 }
  }

  expect_failures = [var.serverless]
}

run "wrong_scaling_with_serverless" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 3 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_with_default_instance" {
  command = plan

  variables {
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 3 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_proxy_reads_with_default_instance" {
  command = plan

  variables {
    instance_class = "db.r8g.large"
    iam_users      = ["orders_app"]
    proxy          = { endpoints = { reader = {} } }
  }

  expect_failures = [var.proxy]
}

run "wrong_scaling_without_reader" {
  command = plan

  variables {
    instance_class      = "db.r8g.large"
    instances           = { a = {} }
    reader_auto_scaling = { max_readers = 3 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "scaling_schedules" {
  command   = apply
  state_key = "scaling_schedules"

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 3, max = 8 }, night = { expression = "cron(0 20 * * ? *)", min = 1, max = 1 } } }
  }

  assert {
    condition     = { for key, action in aws_appautoscaling_scheduled_action.readers : key => [action.name, action.schedule, action.timezone, tostring(action.scalable_target_action[0].min_capacity), tostring(action.scalable_target_action[0].max_capacity)] } == { morning = ["shop-prod-orders-aurora-readers-morning", "cron(0 7 ? * MON-FRI *)", "Europe/Berlin", "3", "8"], night = ["shop-prod-orders-aurora-readers-night", "cron(0 20 * * ? *)", "UTC", "1", "1"] }
    error_message = "The schedules must set their own limits."
  }

  assert {
    condition     = aws_appautoscaling_target.readers[0].max_capacity == 5 && aws_appautoscaling_scheduled_action.readers["morning"].scalable_dimension == aws_appautoscaling_target.readers[0].scalable_dimension
    error_message = "The normal limits must stay."
  }
}

run "wrong_scaling_max" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 16 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_target" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 2, cpu_percent = 101 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_max_below_instances" {
  command = plan

  variables {
    instance_class      = "db.r8g.large"
    instances           = { a = {}, b = {}, c = {} }
    reader_auto_scaling = { max_readers = 1 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_endpoint_label" {
  command = plan

  variables {
    endpoints = { "A" = {} }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_type" {
  command = plan

  variables {
    endpoints = { a = { type = "writer" } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_both_lists" {
  command = plan

  variables {
    instances = { a = {}, b = {} }
    endpoints = { a = { instances = ["a"], excluded_instances = ["b"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_unknown_member" {
  command = plan

  variables {
    endpoints = { a = { instances = ["c"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_one_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "vpc-1"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_no_group" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_port" {
  command = plan

  variables {
    port = 1149
  }

  expect_failures = [var.port]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_no_key" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_database_name" {
  command = plan

  variables {
    database_name = "my-shop"
  }

  expect_failures = [var.database_name]
}

run "wrong_no_user" {
  command = plan

  variables {
    master_user = null
  }

  expect_failures = [var.master_user]
}

run "wrong_user_name" {
  command = plan

  variables {
    master_user = { name = "root-1", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:x-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "wrong_reserved_user" {
  command = plan

  variables {
    master_user = { name = "admin", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:x-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "wrong_secret" {
  command = plan

  variables {
    master_user = { name = "root1", secret_arn = "my-secret" }
  }

  expect_failures = [var.master_user]
}

run "wrong_password_version" {
  command = plan

  variables {
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:x-AbCdEf", password_version = 0 }
  }

  expect_failures = [var.master_user]
}

run "wrong_user_of_second_cluster" {
  command = plan

  variables {
    global = { id = "g", primary_region = "eu-west-1" }
  }

  expect_failures = [var.master_user]
}

run "wrong_database_of_second_cluster" {
  command = plan

  variables {
    master_user   = null
    database_name = "shop"
    global        = { id = "g", primary_region = "eu-west-1" }
  }

  expect_failures = [var.database_name]
}

run "wrong_iam_user" {
  command = plan

  variables {
    iam_users = ["*"]
  }

  expect_failures = [var.iam_users]
}

run "wrong_iam_user_without_login" {
  command = plan

  variables {
    iam_login = false
    iam_users = ["app"]
  }

  expect_failures = [var.iam_users]
}

run "wrong_data_api" {
  command = plan

  variables {
    data_api       = true
    instance_class = "db.t4g.medium"
  }

  expect_failures = [var.data_api]
}

run "wrong_tls_parameter" {
  command = plan

  variables {
    parameters = { "rds.force_ssl" = "0" }
  }

  expect_failures = [var.parameters]
}

run "wrong_replication_parameter" {
  command = plan

  variables {
    parameters   = { "rds.logical_replication" = "0" }
    integrations = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x", data_filter = "include: a.b.*" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_name" {
  command = plan

  variables {
    parameters = { "Work Mem" = "1" }
  }

  expect_failures = [var.parameters]
}

run "wrong_feature" {
  command = plan

  variables {
    associated_roles = { s3 = "arn:aws:iam::111122223333:role/x" }
  }

  expect_failures = [var.associated_roles]
}

run "wrong_role" {
  command = plan

  variables {
    associated_roles = { Lambda = "x" }
  }

  expect_failures = [var.associated_roles]
}

run "wrong_same_role_twice" {
  command = plan

  variables {
    associated_roles = { s3Import = "arn:aws:iam::111122223333:role/x", s3Export = "arn:aws:iam::111122223333:role/x" }
  }

  expect_failures = [var.associated_roles]
}

run "wrong_integration_target" {
  command = plan

  variables {
    integrations = { s = { target_arn = "arn:aws:s3tables:eu-central-1:111122223333:bucket/x", data_filter = "include: a.b.*" } }
  }

  expect_failures = [var.integrations]
}

run "wrong_integration_without_filter" {
  command = plan

  variables {
    integrations = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x" } }
  }

  expect_failures = [var.integrations]
}

run "wrong_integration_with_mysql_84" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.4.mysql_aurora.8.4.7"
    integrations   = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x" } }
  }

  expect_failures = [var.integrations]
}

run "wrong_stream_mode" {
  command = plan

  variables {
    engine          = "aurora-mysql"
    engine_version  = "8.0.mysql_aurora.3.10.0"
    activity_stream = "sync"
  }

  expect_failures = [var.activity_stream]
}

run "wrong_stream_with_aws_key" {
  command = plan

  variables {
    instance_class  = "db.r8g.large"
    encryption      = "aws_key"
    kms_key_arn     = null
    activity_stream = "async"
  }

  expect_failures = [var.activity_stream]
}

run "wrong_stream_with_serverless" {
  command = plan

  variables {
    activity_stream = "async"
  }

  expect_failures = [var.activity_stream]
}

run "wrong_global_without_id" {
  command = plan

  variables {
    master_user = null
    global      = { primary_region = "eu-west-1" }
  }

  expect_failures = [var.global]
}

run "wrong_global_create_and_id" {
  command = plan

  variables {
    global = { create = true, id = "g" }
  }

  expect_failures = [var.global]
}

run "wrong_global_region" {
  command = plan

  variables {
    master_user = null
    global      = { id = "g", primary_region = "Ireland" }
  }

  expect_failures = [var.global]
}

run "wrong_global_with_t_class" {
  command = plan

  variables {
    instance_class = "db.t4g.medium"
    global         = { create = true }
  }

  expect_failures = [var.global]
}

run "wrong_global_with_restore" {
  command = plan

  variables {
    restore = { snapshot_id = "s" }
    global  = { create = true }
  }

  expect_failures = [var.global]
}

run "wrong_global_second_with_scaling" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    master_user         = null
    reader_auto_scaling = { max_readers = 2 }
    global              = { id = "g", primary_region = "eu-west-1" }
  }

  expect_failures = [var.global]
}

run "wrong_restore_empty" {
  command = plan

  variables {
    restore = {}
  }

  expect_failures = [var.restore]
}

run "wrong_restore_time" {
  command = plan

  variables {
    restore = { source_cluster_id = "x", time = "yesterday" }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_clone_with_time" {
  command = plan

  variables {
    restore = { source_cluster_id = "x", clone = true, time = "2026-12-01T10:30:00Z" }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_clone_of_snapshot" {
  command = plan

  variables {
    restore = { snapshot_id = "x", clone = true }
  }

  expect_failures = [var.restore]
}

run "wrong_retention" {
  command = plan

  variables {
    backup_retention_days = 0
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_long_retention" {
  command = plan

  variables {
    backup_retention_days = 36
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_backup_window" {
  command = plan

  variables {
    backup_window = "2:00-3:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_short_backup_window" {
  command = plan

  variables {
    backup_window = "02:00-02:29"
  }

  expect_failures = [var.backup_window]
}

run "wrong_maintenance_window" {
  command = plan

  variables {
    maintenance_window = "Sun:03:00-Sun:04:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_short_maintenance_window" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-sun:03:29"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_major_version_later" {
  command = plan

  variables {
    updates = { allow_major = true }
  }

  expect_failures = [var.updates]
}

run "wrong_insights" {
  command = plan

  variables {
    insights = "paid"
  }

  expect_failures = [var.insights]
}

run "wrong_insights_on_t3" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    instance_class = "db.t3.medium"
  }

  expect_failures = [var.insights]
}

run "wrong_monitoring_interval" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 2 }
  }

  expect_failures = [var.enhanced_monitoring]
}

run "wrong_monitoring_role" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 60 }
    role                = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "wrong_role_and_policies" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 60 }
    role                = { arn = "arn:aws:iam::111122223333:role/x" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
  }

  expect_failures = [var.role]
}

run "wrong_role_without_monitoring" {
  command = plan

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/x" }
  }

  expect_failures = [var.role]
}

run "wrong_policy" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 60 }
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_boundary" {
  command = plan

  variables {
    enhanced_monitoring      = { interval_seconds = 60 }
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_postgres_that_cannot_pause" {
  command = plan

  variables {
    engine_version = "17.2"
  }

  expect_failures = [var.serverless]
}

run "wrong_mysql_that_cannot_pause" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.04.0"
  }

  expect_failures = [var.serverless]
}

run "wrong_old_tls_postgres" {
  command = plan

  variables {
    parameters = { ssl_min_protocol_version = "TLSv1.1" }
  }

  expect_failures = [var.parameters]
}

run "wrong_old_tls_mysql" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    parameters     = { tls_version = "TLSv1.1,TLSv1.2" }
  }

  expect_failures = [var.parameters]
}

run "wrong_compressed_binlog" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    parameters     = { binlog_transaction_compression = "ON" }
    integrations   = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x" } }
  }

  expect_failures = [var.parameters]
}

run "wrong_integration_with_old_postgres" {
  command = plan

  variables {
    engine_version = "15.10"
    integrations   = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x", data_filter = "include: a.b.*" } }
  }

  expect_failures = [var.integrations]
}

run "wrong_integration_with_old_mysql" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.04.2"
    instance_class = "db.r8g.large"
    integrations   = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x" } }
  }

  expect_failures = [var.integrations]
}

run "wrong_integration_in_second_cluster" {
  command = plan

  variables {
    master_user  = null
    global       = { id = "g", primary_region = "eu-west-1" }
    integrations = { s = { target_arn = "arn:aws:redshift:eu-central-1:111122223333:namespace:x", data_filter = "include: a.b.*" } }
  }

  expect_failures = [var.integrations]
}

run "wrong_long_database_name" {
  command = plan

  variables {
    database_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.database_name]
}

run "wrong_global_long_name" {
  command = plan

  variables {
    cluster_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    global       = { create = true }
  }

  expect_failures = [var.global]
}

run "wrong_global_empty_id" {
  command = plan

  variables {
    master_user = null
    global      = { id = "", primary_region = "eu-west-1" }
  }

  expect_failures = [var.global]
}

run "wrong_proxy_without_users" {
  command = plan

  variables {
    proxy = {}
  }

  expect_failures = [var.proxy]
}

run "wrong_proxy_with_six_groups" {
  command = plan

  variables {
    iam_users          = ["app"]
    security_group_ids = [for number in range(6) : "sg-0a1b2c3d4e5f6000${number}"]
    proxy              = {}
  }

  expect_failures = [var.proxy]
}

run "wrong_proxy_iam_users_without_login" {
  command = plan

  variables {
    iam_login = false
    proxy     = { iam_users = ["app"] }
  }

  expect_failures = [var.proxy]
}

run "wrong_proxy_with_old_postgres" {
  command = plan

  variables {
    engine_version = "16.0"
    instance_class = "db.r8g.large"
    iam_users      = ["app"]
    proxy          = {}
  }

  expect_failures = [var.proxy]
}

run "wrong_proxy_with_old_mysql" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.00.1"
    instance_class = "db.r8g.large"
    iam_users      = ["app"]
    proxy          = {}
  }

  expect_failures = [var.proxy]
}

run "wrong_proxy_reads_without_reader" {
  command = plan

  variables {
    instance_class = "db.r8g.large"
    instances      = { a = {} }
    iam_users      = ["app"]
    proxy          = { endpoints = { reader = {} } }
  }

  expect_failures = [var.proxy]
}

run "wrong_proxy_in_second_region_without_reads" {
  command = plan

  variables {
    instance_class = "db.r8g.large"
    master_user    = null
    iam_users      = ["app"]
    global         = { id = "g", primary_region = "eu-west-1" }
    proxy          = {}
  }

  expect_failures = [var.proxy]
}

run "wrong_limitless_version_without_limitless" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_with_normal_version" {
  command = plan

  variables {
    limitless = { max_capacity = 16 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_with_mysql" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    limitless      = { max_capacity = 16 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_too_small" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { min_capacity = 15, max_capacity = 16 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_too_large" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 6145 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_min_above_max" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { min_capacity = 32, max_capacity = 16 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_copies" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 16, standby_copies = 3 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_copies_without_zones" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    subnet_ids     = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
    limitless      = { max_capacity = 16, standby_copies = 2 }
  }

  expect_failures = [var.limitless]
}

run "wrong_limitless_alarm" {
  command = plan

  variables {
    engine_version = "16.11-limitless"
    limitless      = { max_capacity = 16 }
    alarms         = { thresholds = { connections = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_log_type" {
  command = plan

  variables {
    logs = { create = true, types = ["error"] }
  }

  expect_failures = [var.logs]
}

run "wrong_log_type_of_mysql" {
  command = plan

  variables {
    engine         = "aurora-mysql"
    engine_version = "8.0.mysql_aurora.3.10.0"
    logs           = { create = true, types = ["postgresql"] }
  }

  expect_failures = [var.logs]
}

run "wrong_log_retention" {
  command = plan

  variables {
    logs = { retention_days = 4 }
  }

  expect_failures = [var.logs]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 101 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_without_its_feature" {
  command = plan

  variables {
    alarms = { thresholds = { global_lag = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_of_other_engine" {
  command = plan

  variables {
    alarms = { thresholds = { volume_space = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alert_label" {
  command = plan

  variables {
    alerts = { "1" = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:x" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:x.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:x", events = ["backup"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_schedule_label" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { "Day 1" = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_expression" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "0 7 * * *", min = 1, max = 5 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_limits" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 5, max = 1 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_low" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 0, max = 5 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_high" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 16 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "scaling_with_own_waits_and_dates" {
  command   = apply
  state_key = "scaling_waits"

  variables {
    instances      = { a = {}, b = {} }
    instance_class = "db.r8g.large"
    reader_auto_scaling = {
      max_readers                 = 5
      wait_after_removing_seconds = 86400
      wait_after_adding_seconds   = 0
      schedules = {
        sale    = { expression = "cron(0 7 * * ? *)", min = 3, max = 5, start = "2027-11-20T00:00:00Z", end = "2027-11-30T00:00:00Z" }
        morning = { expression = "cron(0 7 * * ? *)", min = 2, max = 5 }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 86400 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 0
    error_message = "The waiting times must reach the policy."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.readers["sale"].start_time == "2027-11-20T00:00:00Z" && aws_appautoscaling_scheduled_action.readers["sale"].end_time == "2027-11-30T00:00:00Z" && aws_appautoscaling_scheduled_action.readers["morning"].start_time == null && aws_appautoscaling_scheduled_action.readers["morning"].end_time == null
    error_message = "Dates must reach only their own schedule."
  }
}

run "scaling_without_own_waits" {
  command   = apply
  state_key = "scaling_waits"

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5 }
  }

  assert {
    condition     = aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 300 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 300 && length(aws_appautoscaling_scheduled_action.readers) == 0
    error_message = "Without own waiting times it must be 300 seconds. The provider sends 0 for a missing one."
  }
}

run "wrong_scale_in_cooldown" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, wait_after_removing_seconds = -1 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scale_out_cooldown" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, wait_after_adding_seconds = 86401 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_start" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 5, start = "2027-11-20" } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_end" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 5, end = "2027-13-20T00:00:00Z" } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "schedule_that_ends_before_it_starts" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    instance_class      = "db.r8g.large"
    reader_auto_scaling = { max_readers = 5, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 5, start = "2027-11-30T00:00:00Z", end = "2027-11-20T00:00:00Z" } } }
  }

  expect_failures = [var.reader_auto_scaling]
}
