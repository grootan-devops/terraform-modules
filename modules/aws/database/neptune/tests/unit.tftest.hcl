variables {
  application        = "shop"
  environment        = "prod"
  name               = "graph"
  engine_version     = "1.5.0.1"
  instance_class     = "db.r8g.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-0a1b2c3d" }
  }

  mock_resource "aws_neptune_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_state      = "Enabled"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_neptune_cluster" {
    defaults = {
      id                  = "shop-prod-graph"
      arn                 = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-graph"
      cluster_resource_id = "cluster-ABCD1234EFGH5678IJKL9012"
      endpoint            = "shop-prod-graph.cluster-abcdefgh1234.us-east-1.neptune.amazonaws.com"
      reader_endpoint     = "shop-prod-graph.cluster-ro-abcdefgh1234.us-east-1.neptune.amazonaws.com"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_neptune_cluster_endpoint" {
    defaults = { endpoint = "shop-prod-graph-mocked.cluster-custom-abcdefgh1234.us-east-1.neptune.amazonaws.com" }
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
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_resource "aws_neptune_cluster" {
    defaults = { cluster_resource_id = "cluster-ABCD1234EFGH5678IJKL9012", arn = "arn:aws-cn:rds:cn-north-1:111122223333:cluster:shop-prod-graph" }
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
  command = apply

  state_key = "defaults"

  assert {
    condition     = aws_neptune_cluster.this.cluster_identifier == "shop-prod-graph" && aws_neptune_cluster.this.engine == "neptune" && aws_neptune_cluster.this.engine_version == "1.5.0.1" && aws_neptune_cluster.this.port == 8182 && aws_neptune_cluster.this.network_type == "IPV4" && aws_neptune_cluster.this.storage_type == "standard"
    error_message = "The cluster must have the base name, your version and the defaults of Neptune."
  }

  assert {
    condition     = aws_neptune_cluster.this.storage_encrypted && aws_neptune_cluster.this.kms_key_arn == var.kms_key_arn && aws_neptune_cluster.this.iam_database_authentication_enabled && aws_neptune_cluster.this.deletion_protection && !aws_neptune_cluster.this.skip_final_snapshot && aws_neptune_cluster.this.final_snapshot_identifier == "shop-prod-graph-final" && aws_neptune_cluster.this.copy_tags_to_snapshot && aws_neptune_cluster.this.backup_retention_period == 7
    error_message = "Encryption with your key, IAM login, deletion protection, final snapshot and 7 days of backups must be on."
  }

  assert {
    condition     = aws_neptune_cluster.this.apply_immediately && !aws_neptune_cluster.this.allow_major_version_upgrade && aws_neptune_cluster.this.vpc_security_group_ids == toset(["sg-0a1b2c3d4e5f60001"]) && aws_neptune_cluster.this.neptune_subnet_group_name == "shop-prod-graph" && length(aws_neptune_subnet_group.this.subnet_ids) == 3
    error_message = "The cluster must use your groups and subnets."
  }

  assert {
    condition     = length(aws_neptune_cluster.this.serverless_v2_scaling_configuration) == 0 && length(coalesce(aws_neptune_cluster.this.enable_cloudwatch_logs_exports, [])) == 0
    error_message = "No serverless range and no logs by default."
  }

  assert {
    condition     = aws_neptune_cluster.this.snapshot_identifier == null && aws_neptune_cluster.this.global_cluster_identifier == null && length(aws_neptune_global_cluster.this) == 0 && length(aws_appautoscaling_target.readers) == 0 && length(aws_appautoscaling_policy.readers) == 0 && length(aws_neptune_cluster_endpoint.this) == 0 && length(aws_neptune_event_subscription.alert) == 0 && length(module.log_group) == 0 && length(output.alarm_arns) == 0
    error_message = "Nothing optional by default."
  }

  assert {
    condition     = { for label, instance in aws_neptune_cluster_instance.this : label => "${instance.identifier} ${instance.availability_zone} ${instance.instance_class} ${instance.promotion_tier}" } == { a = "shop-prod-graph-a us-east-1a db.r8g.large 1" }
    error_message = "One instance by default."
  }

  assert {
    condition     = alltrue([for instance in aws_neptune_cluster_instance.this : !instance.publicly_accessible && !instance.auto_minor_version_upgrade && !instance.apply_immediately && instance.port == 8182 && instance.neptune_parameter_group_name == "shop-prod-graph-neptune1-5" && instance.neptune_subnet_group_name == "shop-prod-graph"])
    error_message = "The instances must be private and use the groups of the module."
  }

  assert {
    condition     = aws_neptune_cluster_parameter_group.this.name == "shop-prod-graph-neptune1-5" && aws_neptune_cluster_parameter_group.this.family == "neptune1.5" && aws_neptune_parameter_group.this.family == "neptune1.5" && aws_neptune_cluster.this.neptune_cluster_parameter_group_name == "shop-prod-graph-neptune1-5" && aws_neptune_cluster.this.neptune_instance_parameter_group_name == "shop-prod-graph-neptune1-5"
    error_message = "The parameter groups must fit the version."
  }

  assert {
    condition     = { for parameter in aws_neptune_cluster_parameter_group.this.parameter : parameter.name => "${parameter.value} ${parameter.apply_method}" } == { neptune_enable_audit_log = "0 pending-reboot", neptune_enable_slow_query_log = "disabled pending-reboot" } && length(aws_neptune_parameter_group.this.parameter) == 0
    error_message = "Logs are off, and nothing else is set."
  }

  assert {
    condition     = aws_neptune_cluster.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-graph", ManagedBy = "Terraform" }) && aws_neptune_cluster_instance.this["a"].tags["Name"] == "shop-prod-graph-a"
    error_message = "The governance tags must be on the cluster and the instances."
  }

  assert {
    condition     = output.id == "shop-prod-graph" && output.arn == "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-graph" && startswith(output.endpoint, "shop-prod-graph.cluster-abc") && startswith(output.reader_endpoint, "shop-prod-graph.cluster-ro-") && output.port == 8182 && output.resource_id == "cluster-ABCD1234EFGH5678IJKL9012" && output.global_id == null && length(output.custom_endpoints) == 0
    error_message = "The outputs must name the cluster."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadGraph", Effect = "Allow", Action = ["neptune-db:GetEngineStatus", "neptune-db:GetGraphSummary", "neptune-db:GetQueryStatus", "neptune-db:GetStatisticsStatus", "neptune-db:ReadDataViaQuery"], Resource = "arn:aws:neptune-db:us-east-1:111122223333:cluster-ABCD1234EFGH5678IJKL9012/*" }] }
    error_message = "The reader policy must only read this cluster."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadAndWriteGraph", Effect = "Allow", Action = ["neptune-db:CancelQuery", "neptune-db:DeleteDataViaQuery", "neptune-db:GetEngineStatus", "neptune-db:GetGraphSummary", "neptune-db:GetQueryStatus", "neptune-db:GetStatisticsStatus", "neptune-db:ReadDataViaQuery", "neptune-db:WriteDataViaQuery"], Resource = "arn:aws:neptune-db:us-east-1:111122223333:cluster-ABCD1234EFGH5678IJKL9012/*" }] }
    error_message = "The writer policy must read and write this cluster, and nothing more."
  }

  assert {
    condition     = jsondecode(output.loader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "LoadGraph", Effect = "Allow", Action = ["neptune-db:CancelLoaderJob", "neptune-db:GetEngineStatus", "neptune-db:GetLoaderJobStatus", "neptune-db:ListLoaderJobs", "neptune-db:StartLoaderJob"], Resource = "arn:aws:neptune-db:us-east-1:111122223333:cluster-ABCD1234EFGH5678IJKL9012/*" }] }
    error_message = "The loader policy must only load into this cluster."
  }
}

run "nulls" {
  command = apply

  state_key = "nulls"

  variables {
    cluster_name          = null
    tags                  = null
    updates               = null
    instances             = null
    serverless            = null
    reader_auto_scaling   = null
    endpoints             = null
    port                  = null
    public_access         = null
    encryption            = null
    iam_login             = null
    associated_roles      = null
    io_optimized          = null
    parameters            = null
    backup_retention_days = null
    backup_window         = null
    maintenance_window    = null
    deletion_protection   = null
    final_snapshot        = null
    restore               = null
    global                = null
    logs                  = null
    alarms                = null
    alerts                = null
    analytics_graphs      = null
    analytics_import      = null
  }

  assert {
    condition     = aws_neptune_cluster.this.cluster_identifier == "shop-prod-graph" && length(aws_neptune_cluster_instance.this) == 1 && aws_neptune_cluster.this.port == 8182 && aws_neptune_cluster.this.iam_database_authentication_enabled && aws_neptune_cluster.this.deletion_protection && aws_neptune_cluster.this.backup_retention_period == 7 && length(module.log_group) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  state_key = "null_fields"

  variables {
    instances           = { a = { instance_class = null, promotion_tier = null }, b = {} }
    serverless          = { min_capacity = null, max_capacity = null }
    reader_auto_scaling = { max_readers = 3, cpu_percent = null, scale_in = null }
    updates             = { immediately = null, auto_minor = null, allow_major = null }
    endpoints           = { reports = { type = null, instances = ["a"], excluded_instances = null } }
    global              = { create = null, id = null }
    logs                = { create = null, types = null, retention_days = null }
    alarms              = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts              = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_neptune_cluster_instance.this["a"].promotion_tier == 1 && aws_neptune_cluster_instance.this["a"].instance_class == "db.r8g.large" && aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].max_capacity == 16 && aws_appautoscaling_target.readers[0].min_capacity == 1 && aws_neptune_cluster_endpoint.this["reports"].endpoint_type == "READER" && length(module.log_group) == 0 && aws_neptune_event_subscription.alert["all-cluster"].enabled
    error_message = "null fields must use the defaults."
  }
}

run "names" {
  command = apply

  state_key = "names"

  variables {
    name         = "graph-of-all-recommendations-of-the-shop-for-customers-in-europe"
    instances    = { a = {} }
    cluster_name = "a234567890123456789012345678901234567890123456789012345678901"
    tags         = { Team = "graph", Name = "wrong" }
  }

  assert {
    condition     = length(aws_neptune_cluster.this.cluster_identifier) == 61 && length(aws_neptune_cluster_instance.this["a"].identifier) == 63 && aws_neptune_subnet_group.this.name == aws_neptune_cluster.this.cluster_identifier
    error_message = "The longest name must work."
  }

  assert {
    condition     = aws_neptune_cluster.this.tags["Team"] == "graph" && aws_neptune_cluster.this.tags["Name"] == "shop-prod-graph-of-all-recommendations-of-the-shop-for-customers-in-europe"
    error_message = "The tag must keep the full name, and the governance tags must win."
  }
}

run "serverless" {
  command = apply

  state_key = "serverless"

  variables {
    instance_class = "db.serverless"
  }

  assert {
    condition     = aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 1 && aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].max_capacity == 16 && aws_neptune_cluster_instance.this["a"].instance_class == "db.serverless"
    error_message = "Serverless must have a small range by default."
  }
}

run "serverless_limits" {
  command = plan

  variables {
    instance_class = "db.serverless"
    serverless     = { min_capacity = 1, max_capacity = 2.5 }
  }

  assert {
    condition     = aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].max_capacity == 2.5
    error_message = "The smallest range must work."
  }
}

run "serverless_limits_high" {
  command = plan

  variables {
    instance_class = "db.serverless"
    serverless     = { min_capacity = 128, max_capacity = 128 }
  }

  assert {
    condition     = aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 128
    error_message = "The largest range must work."
  }
}

run "instances" {
  command = apply

  state_key = "instances"

  variables {
    instances = {
      a       = {}
      b       = { promotion_tier = 0 }
      c       = { instance_class = "db.serverless", promotion_tier = 2 }
      reports = { instance_class = "db.x2iedn.32xlarge", promotion_tier = 15 }
    }
    serverless            = { min_capacity = 4, max_capacity = 32 }
    updates               = { immediately = true, auto_minor = true }
    maintenance_window    = "sun:23:45-mon:00:15"
    backup_window         = "22:45-23:45"
    backup_retention_days = 35
    port                  = 65535
    io_optimized          = true
  }

  assert {
    condition     = { for label, instance in aws_neptune_cluster_instance.this : label => "${instance.availability_zone} ${instance.instance_class} ${instance.promotion_tier}" } == { a = "us-east-1a db.r8g.large 1", b = "us-east-1b db.r8g.large 0", c = "us-east-1c db.serverless 2", reports = "us-east-1a db.x2iedn.32xlarge 15" }
    error_message = "Each instance must have its own size and tier, over all zones."
  }

  assert {
    condition     = aws_neptune_cluster.this.serverless_v2_scaling_configuration[0].min_capacity == 4 && aws_neptune_cluster.this.network_type == "IPV4" && aws_neptune_cluster.this.storage_type == "iopt1" && aws_neptune_cluster.this.port == 65535 && aws_neptune_cluster.this.backup_retention_period == 35 && aws_neptune_cluster.this.preferred_backup_window == "22:45-23:45" && aws_neptune_cluster.this.preferred_maintenance_window == "sun:23:45-mon:00:15"
    error_message = "The settings must reach the cluster."
  }

  assert {
    condition     = alltrue([for instance in aws_neptune_cluster_instance.this : instance.apply_immediately && instance.auto_minor_version_upgrade && instance.port == 65535 && instance.preferred_maintenance_window == "sun:23:45-mon:00:15"])
    error_message = "The settings must reach the instances."
  }
}

run "sixteen_instances" {
  command = plan

  variables {
    instances             = { for number in range(16) : "i${number}" => {} }
    backup_retention_days = 1
    port                  = 1150
  }

  assert {
    condition     = length(aws_neptune_cluster_instance.this) == 16 && aws_neptune_cluster.this.backup_retention_period == 1 && aws_neptune_cluster.this.port == 1150
    error_message = "One writer and 15 readers must work."
  }
}

run "auto_scaling_on" {
  command = apply

  state_key = "scaling"

  variables {
    reader_auto_scaling = { max_readers = 15, cpu_percent = 70 }
    instances           = { a = {}, b = {}, c = {} }
  }

  assert {
    condition     = aws_appautoscaling_target.readers[0].resource_id == "cluster:shop-prod-graph" && aws_appautoscaling_target.readers[0].service_namespace == "neptune" && aws_appautoscaling_target.readers[0].scalable_dimension == "neptune:cluster:ReadReplicaCount" && aws_appautoscaling_target.readers[0].min_capacity == 2 && aws_appautoscaling_target.readers[0].max_capacity == 15
    error_message = "The target must be the readers of this cluster."
  }

  assert {
    condition     = aws_appautoscaling_policy.readers[0].name == "shop-prod-graph-neptune-readers" && aws_appautoscaling_policy.readers[0].policy_type == "TargetTrackingScaling" && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].target_value == 70 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 300 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 300 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "NeptuneReaderAverageCPUUtilization"
    error_message = "The policy must follow the CPU of the readers."
  }

  assert {
    condition     = !aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].disable_scale_in
    error_message = "Readers must go again when the CPU is low."
  }
}

run "auto_scaling_only_adds" {
  command   = apply
  state_key = "scaling"

  variables {
    reader_auto_scaling = { max_readers = 15, scale_in = false }
    instances           = { a = {}, b = {}, c = {} }
  }

  assert {
    condition     = aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].disable_scale_in
    error_message = "scale_in = false must keep the readers."
  }
}

run "scaling_schedules" {
  command   = apply
  state_key = "scaling"

  variables {
    reader_auto_scaling = { max_readers = 5, schedules = { morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 3, max = 8 }, night = { expression = "cron(0 20 * * ? *)", min = 1, max = 1 } } }
    instances           = { a = {}, b = {} }
  }

  assert {
    condition     = { for key, action in aws_appautoscaling_scheduled_action.readers : key => [action.name, action.schedule, action.timezone, tostring(action.scalable_target_action[0].min_capacity), tostring(action.scalable_target_action[0].max_capacity)] } == { morning = ["shop-prod-graph-neptune-readers-morning", "cron(0 7 ? * MON-FRI *)", "Europe/Berlin", "3", "8"], night = ["shop-prod-graph-neptune-readers-night", "cron(0 20 * * ? *)", "UTC", "1", "1"] }
    error_message = "The schedules must set their own limits."
  }

  assert {
    condition     = aws_appautoscaling_target.readers[0].max_capacity == 5 && aws_appautoscaling_scheduled_action.readers["morning"].scalable_dimension == aws_appautoscaling_target.readers[0].scalable_dimension
    error_message = "The normal limits must stay."
  }
}

run "auto_scaling_off" {
  command = apply

  state_key = "scaling"

  assert {
    condition     = length(aws_appautoscaling_target.readers) == 0 && length(aws_appautoscaling_policy.readers) == 0 && length(aws_appautoscaling_scheduled_action.readers) == 0 && aws_neptune_cluster.this.id == run.auto_scaling_on.id
    error_message = "Auto scaling must go, and the cluster must stay."
  }
}

run "endpoints_on" {
  command = apply

  state_key = "endpoints"

  variables {
    instances = { a = {}, b = {}, reports = {} }
    endpoints = {
      reports = { type = "any", instances = ["reports"] }
      apps    = { excluded_instances = ["reports", "a"] }
    }
  }

  assert {
    condition     = aws_neptune_cluster_endpoint.this["reports"].cluster_endpoint_identifier == "shop-prod-graph-reports" && aws_neptune_cluster_endpoint.this["reports"].endpoint_type == "ANY" && aws_neptune_cluster_endpoint.this["reports"].static_members == toset(["shop-prod-graph-reports"]) && aws_neptune_cluster_endpoint.this["reports"].excluded_members == null
    error_message = "The endpoint must have only this instance."
  }

  assert {
    condition     = aws_neptune_cluster_endpoint.this["apps"].endpoint_type == "READER" && aws_neptune_cluster_endpoint.this["apps"].excluded_members == toset(["shop-prod-graph-a", "shop-prod-graph-reports"]) && aws_neptune_cluster_endpoint.this["apps"].static_members == null && join(",", keys(output.custom_endpoints)) == "apps,reports"
    error_message = "The endpoint must have all other readers."
  }
}

run "endpoints_off" {
  command = apply

  state_key = "endpoints"

  assert {
    condition     = length(aws_neptune_cluster_endpoint.this) == 0 && length(aws_neptune_cluster_instance.this) == 1 && aws_neptune_cluster.this.id == run.endpoints_on.id
    error_message = "The endpoints must go, and the cluster must stay."
  }
}

run "aws_key" {
  command = apply

  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    logs        = { create = true }
  }

  assert {
    condition     = aws_neptune_cluster.this.storage_encrypted && length(data.aws_kms_key.this) == 0 && length(module.log_group) == 2
    error_message = "The AWS key must encrypt the cluster, also with logs."
  }
}

run "no_iam_login" {
  command = apply

  state_key = "no_iam_login"

  variables {
    iam_login = false
  }

  assert {
    condition     = !aws_neptune_cluster.this.iam_database_authentication_enabled && output.reader_policy_json == null && output.writer_policy_json == null && output.loader_policy_json == null
    error_message = "Without IAM login there is no policy."
  }
}

run "public_access" {
  command = apply

  state_key = "public_access"

  variables {
    public_access = true
  }

  assert {
    condition     = alltrue([for instance in aws_neptune_cluster_instance.this : instance.publicly_accessible])
    error_message = "All instances must be public."
  }
}

run "no_protection" {
  command = apply

  state_key = "no_protection"

  variables {
    deletion_protection = false
    final_snapshot      = false
  }

  assert {
    condition     = !aws_neptune_cluster.this.deletion_protection && aws_neptune_cluster.this.skip_final_snapshot && aws_neptune_cluster.this.final_snapshot_identifier == null
    error_message = "Both protections can be off."
  }
}

run "roles_on" {
  command = apply

  state_key = "roles"

  variables {
    associated_roles = { load = "arn:aws:iam::111122223333:role/graph-load", export = "arn:aws:iam::111122223333:role/graph-export" }
  }

  assert {
    condition     = aws_neptune_cluster.this.iam_roles == toset(["arn:aws:iam::111122223333:role/graph-load", "arn:aws:iam::111122223333:role/graph-export"])
    error_message = "The cluster must have both roles."
  }
}

run "roles_off" {
  command = apply

  state_key = "roles"

  assert {
    condition     = length(aws_neptune_cluster.this.iam_roles) == 0
    error_message = "The roles must go."
  }
}

run "parameters_on" {
  command = apply

  state_key = "parameters"

  variables {
    parameters = {
      neptune_query_timeout            = "10"
      neptune_streams                  = "1"
      neptune_streams_expiry_days      = "90"
      neptune_slow_query_log_threshold = "0"
      neptune_lab_mode                 = "ObjectIndex=enabled"
      neptune_dfe_query_engine         = "enabled"
      neptune_result_cache             = "1"
    }
  }

  assert {
    condition     = { for parameter in aws_neptune_cluster_parameter_group.this.parameter : parameter.name => "${parameter.value} ${parameter.apply_method}" } == { neptune_enable_audit_log = "0 pending-reboot", neptune_enable_slow_query_log = "disabled pending-reboot", neptune_query_timeout = "10 pending-reboot", neptune_streams = "1 pending-reboot", neptune_streams_expiry_days = "90 pending-reboot", neptune_slow_query_log_threshold = "0 immediate", neptune_lab_mode = "ObjectIndex=enabled pending-reboot" }
    error_message = "The cluster parameters must be in the cluster group."
  }

  assert {
    condition     = { for parameter in aws_neptune_parameter_group.this.parameter : parameter.name => "${parameter.value} ${parameter.apply_method}" } == { neptune_dfe_query_engine = "enabled pending-reboot", neptune_result_cache = "1 pending-reboot" }
    error_message = "The instance parameters must be in the instance group."
  }

  assert {
    condition     = can(regex("^shop-prod-graph-neptune1-5-[0-9a-f]{6}$", aws_neptune_cluster_parameter_group.this.name)) && aws_neptune_parameter_group.this.name == "shop-prod-graph-neptune1-5"
    error_message = "Only the cluster group must get a name for its parameters. Readers of auto scaling hold the instance group."
  }
}

run "parameters_value" {
  command = apply

  state_key = "parameters"

  variables {
    parameters = {
      neptune_query_timeout            = "2147483647"
      neptune_streams                  = "0"
      neptune_streams_expiry_days      = "1"
      neptune_slow_query_log_threshold = "0"
      neptune_lab_mode                 = "ObjectIndex=enabled"
      neptune_dfe_query_engine         = "viaQueryHint"
      neptune_result_cache             = "0"
    }
  }

  assert {
    condition     = strcontains(aws_neptune_cluster_parameter_group.this.name, substr(md5("neptune_lab_mode,neptune_query_timeout,neptune_slow_query_log_threshold,neptune_streams,neptune_streams_expiry_days"), 0, 6))
    error_message = "Another value must keep the group: only the names of the parameters count."
  }
}

run "parameters_off" {
  command = apply

  state_key = "parameters"

  assert {
    condition     = aws_neptune_cluster_parameter_group.this.name == "shop-prod-graph-neptune1-5" && aws_neptune_cluster.this.neptune_cluster_parameter_group_name == "shop-prod-graph-neptune1-5" && alltrue([for instance in aws_neptune_cluster_instance.this : instance.neptune_parameter_group_name == "shop-prod-graph-neptune1-5"]) && aws_neptune_cluster.this.id == output.id
    error_message = "A removed parameter must lead to a new group without it."
  }
}

run "logs_on" {
  command = apply

  state_key = "logs"

  variables {
    logs = { create = true }
  }

  assert {
    condition     = aws_neptune_cluster.this.enable_cloudwatch_logs_exports == toset(["audit", "slowquery"]) && module.log_group["audit"].name == "/aws/neptune/shop-prod-graph/audit" && module.log_group["slowquery"].name == "/aws/neptune/shop-prod-graph/slowquery"
    error_message = "Both logs must go to the log groups of the module."
  }

  assert {
    condition     = { for parameter in aws_neptune_cluster_parameter_group.this.parameter : parameter.name => "${parameter.value} ${parameter.apply_method}" } == { neptune_enable_audit_log = "1 pending-reboot", neptune_enable_slow_query_log = "info immediate" }
    error_message = "The parameters must turn on both logs."
  }
}

run "logs_one" {
  command = apply

  state_key = "logs"

  variables {
    logs = { create = true, types = ["slowquery"], retention_days = 0 }
  }

  assert {
    condition     = aws_neptune_cluster.this.enable_cloudwatch_logs_exports == toset(["slowquery"]) && join(",", keys(module.log_group)) == "slowquery" && { for parameter in aws_neptune_cluster_parameter_group.this.parameter : parameter.name => "${parameter.value} ${parameter.apply_method}" }["neptune_enable_audit_log"] == "0 pending-reboot"
    error_message = "Only the slow query log must stay."
  }
}

run "logs_off" {
  command = apply

  state_key = "logs"

  assert {
    condition     = length(module.log_group) == 0 && aws_neptune_cluster.this.id == output.id && { for parameter in aws_neptune_cluster_parameter_group.this.parameter : parameter.name => "${parameter.value} ${parameter.apply_method}" }["neptune_enable_slow_query_log"] == "disabled pending-reboot"
    error_message = "The logs must go, and the cluster must stay."
  }
}

run "global_on" {
  command = apply

  state_key = "global"

  variables {
    global = { create = true }
  }

  assert {
    condition     = aws_neptune_global_cluster.this[0].global_cluster_identifier == "shop-prod-graph-global" && aws_neptune_global_cluster.this[0].source_db_cluster_identifier == "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-graph" && aws_neptune_global_cluster.this[0].deletion_protection && output.global_id == "shop-prod-graph-global"
    error_message = "The global database must start from this cluster."
  }
}

run "global_off" {
  command = apply

  state_key = "global"

  assert {
    condition     = length(aws_neptune_global_cluster.this) == 0 && output.global_id == null && aws_neptune_cluster.this.id == run.global_on.id
    error_message = "The global database must go, and the cluster must stay."
  }
}

run "global_join" {
  command = apply

  state_key = "join"

  variables {
    global = { id = "shop-prod-graph-global" }
  }

  assert {
    condition     = aws_neptune_cluster.this.global_cluster_identifier == "shop-prod-graph-global" && length(aws_neptune_cluster_instance.this) == 1 && length(aws_neptune_global_cluster.this) == 0 && output.global_id == null
    error_message = "The cluster must join, and must not make a second global database."
  }
}

run "global_left_out_later" {
  command = plan

  state_key = "join"

  assert {
    condition     = aws_neptune_cluster.this.global_cluster_identifier == "shop-prod-graph-global"
    error_message = "Leaving out the ID must change nothing."
  }

  expect_failures = [check.global]
}

run "global_join_without_instances" {
  command = apply

  state_key = "global_join_without_instances"

  variables {
    global    = { id = "shop-prod-graph-global" }
    instances = {}
    alerts    = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = length(aws_neptune_cluster_instance.this) == 0 && join(",", keys(aws_neptune_event_subscription.alert)) == "all-cluster"
    error_message = "A copy without instances must work."
  }
}

run "global_too_late_first" {
  command = apply

  state_key = "late"
}

run "global_too_late" {
  command = plan

  state_key = "late"

  variables {
    global = { id = "shop-prod-graph-global" }
  }

  expect_failures = [check.global]
}

run "restore" {
  command = apply

  state_key = "restore"

  variables {
    restore = { snapshot_id = "arn:aws:rds:us-east-1:111122223333:cluster-snapshot:shop-prod-graph-final" }
  }

  assert {
    condition     = aws_neptune_cluster.this.snapshot_identifier == "arn:aws:rds:us-east-1:111122223333:cluster-snapshot:shop-prod-graph-final"
    error_message = "The cluster must start from the snapshot."
  }
}

run "restore_other_later" {
  command = apply

  state_key = "restore"

  variables {
    restore = { snapshot_id = "rds:other-2026-01-01-01-00" }
  }

  assert {
    condition     = aws_neptune_cluster.this.snapshot_identifier == "arn:aws:rds:us-east-1:111122223333:cluster-snapshot:shop-prod-graph-final" && aws_neptune_cluster.this.id == run.restore.id
    error_message = "Another snapshot later must change nothing."
  }
}

run "upgrade_before" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine_version = "1.4.8.1"
  }

  assert {
    condition     = aws_neptune_cluster.this.engine_version == "1.4.8.1" && aws_neptune_cluster_parameter_group.this.family == "neptune1.4" && !aws_neptune_cluster.this.allow_major_version_upgrade
    error_message = "The cluster must get your version and the groups for it."
  }
}

run "upgrade_minor" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine_version = "1.4.10.0"
  }

  assert {
    condition     = aws_neptune_cluster.this.engine_version == "1.4.10.0" && aws_neptune_cluster_parameter_group.this.name == "shop-prod-graph-neptune1-4" && output.id == run.upgrade_before.id
    error_message = "A higher version must reach the same cluster, with the same groups."
  }
}

run "upgrade_major" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine_version = "1.5.0.1"
    updates        = { allow_major = true }
  }

  assert {
    condition     = aws_neptune_cluster.this.engine_version == "1.5.0.1" && aws_neptune_cluster.this.allow_major_version_upgrade && output.id == run.upgrade_before.id
    error_message = "A major upgrade must reach the same cluster."
  }

  assert {
    condition     = aws_neptune_cluster.this.neptune_cluster_parameter_group_name == "shop-prod-graph-neptune1-5" && aws_neptune_cluster.this.neptune_instance_parameter_group_name == "shop-prod-graph-neptune1-5" && aws_neptune_parameter_group.this.family == "neptune1.5"
    error_message = "A major upgrade must bring both groups of the new version."
  }
}

run "alarms_on" {
  command = apply

  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "cpu,queued_requests,server_errors,storage_left"
    error_message = "Only the alarms with a good default must exist."
  }

  assert {
    condition     = local.alarms["cpu"].threshold == 80 && local.alarms["cpu"].dimensions["DBClusterIdentifier"] == "shop-prod-graph" && local.alarms["cpu"].namespace == "AWS/Neptune" && local.alarms["cpu"].comparison_operator == "GreaterThanThreshold" && local.alarms["storage_left"].comparison_operator == "LessThanThreshold" && local.alarms["storage_left"].threshold == 10995116277760
    error_message = "The alarms must watch this cluster in the right direction."
  }
}

run "two_instances" {
  command = plan

  variables {
    instances = { a = {}, b = {} }
    alarms    = { create = true }
  }

  assert {
    condition     = { for label, instance in aws_neptune_cluster_instance.this : label => instance.availability_zone } == { a = "us-east-1a", b = "us-east-1b" }
    error_message = "A second instance goes to another zone."
  }

  assert {
    condition     = contains(keys(local.alarms), "replica_lag") && local.alarms["replica_lag"].threshold == 1000
    error_message = "With a reader there is an alarm for its lag."
  }
}

run "alarms_all" {
  command = apply

  state_key = "alarms"

  variables {
    instance_class = "db.serverless"
    instances      = { a = {}, b = { instance_class = "db.t4g.medium" } }
    alarms         = { create = true, disabled = ["cpu"], thresholds = { capacity = 1, client_errors = 0, cache_hit_ratio = 99.9, free_memory = 1, global_lag = 0, surplus_credits = 3, cpu = 50, replica_lag = 5 } }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "cache_hit_ratio,capacity,client_errors,free_memory,global_lag,queued_requests,replica_lag,server_errors,storage_left,surplus_credits"
    error_message = "All alarms but the disabled one must exist."
  }

  assert {
    condition     = local.alarms["capacity"].threshold == 1 && local.alarms["replica_lag"].threshold == 5 && local.alarms["global_lag"].metric_queries["lag"].expression == "SELECT MAX(GlobalDbProgressLag) FROM \"AWS/Neptune\" WHERE DBClusterIdentifier = 'shop-prod-graph'" && local.alarms["global_lag"].namespace == null && local.alarms["cache_hit_ratio"].comparison_operator == "LessThanThreshold"
    error_message = "Your thresholds must count."
  }
}

run "alarms_serverless_defaults" {
  command = apply

  state_key = "alarms_serverless_defaults"

  variables {
    instance_class = "db.serverless"
    instances      = { a = {}, b = { instance_class = "db.t3.medium" } }
    alarms         = { create = true }
  }

  assert {
    condition     = local.alarms["capacity"].threshold == 90 && local.alarms["surplus_credits"].threshold == 0
    error_message = "Serverless and burstable instances must have their own alarms."
  }
}

run "alarms_off" {
  command = apply

  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "The alarms must go."
  }
}

run "alerts_on" {
  command = apply

  state_key = "alerts"

  variables {
    alerts = {
      operations = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      backups    = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["backup", "configuration change"], enabled = false }
    }
  }

  assert {
    condition     = join(",", keys(aws_neptune_event_subscription.alert)) == "backups-instances,operations-cluster,operations-instances"
    error_message = "A category that only instances have must not make a message for the cluster."
  }

  assert {
    condition     = aws_neptune_event_subscription.alert["operations-cluster"].name == "shop-prod-graph-neptune-operations-cluster" && aws_neptune_event_subscription.alert["operations-cluster"].source_type == "db-cluster" && aws_neptune_event_subscription.alert["operations-cluster"].source_ids == toset(["shop-prod-graph"]) && aws_neptune_event_subscription.alert["operations-cluster"].event_categories == toset(["failover", "maintenance", "notification"])
    error_message = "The cluster must send its own events."
  }

  assert {
    condition     = aws_neptune_event_subscription.alert["operations-instances"].source_type == "db-instance" && aws_neptune_event_subscription.alert["operations-instances"].source_ids == toset(["shop-prod-graph-a"]) && aws_neptune_event_subscription.alert["operations-instances"].event_categories == toset(["availability", "failover", "failure", "maintenance", "notification"]) && !aws_neptune_event_subscription.alert["backups-instances"].enabled
    error_message = "The instances must send their own events, and a paused alert is off."
  }
}

run "alerts_off" {
  command = apply

  state_key = "alerts"

  assert {
    condition     = length(aws_neptune_event_subscription.alert) == 0
    error_message = "The alerts must go."
  }
}

run "china" {
  command = apply

  state_key = "china"

  providers = { aws = aws.china }

  variables {
    kms_key_arn = null
    encryption  = "aws_key"
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[0].Resource == "arn:aws-cn:neptune-db:cn-north-1:111122223333:cluster-ABCD1234EFGH5678IJKL9012/*"
    error_message = "The policy must work in China."
  }
}

run "wrong_china_logs" {
  command = plan

  providers = { aws = aws.china }

  variables {
    kms_key_arn = null
    encryption  = "aws_key"
    logs        = { create = true }
  }

  expect_failures = [aws_neptune_cluster.this]
}

run "fixed_first" {
  command = apply

  state_key = "fixed"
}

run "wrong_new_name" {
  command = plan

  state_key = "fixed"

  variables {
    name = "other"
  }

  expect_failures = [aws_neptune_cluster.this]
}

run "wrong_new_cluster_name" {
  command = plan

  state_key = "fixed"

  variables {
    cluster_name = "other"
  }

  expect_failures = [aws_neptune_cluster.this]
}

run "wrong_new_port" {
  command = plan

  state_key = "fixed"

  variables {
    port = 8183
  }

  expect_failures = [aws_neptune_cluster.this]
}

run "wrong_new_key" {
  command = plan

  state_key = "fixed"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"
  }

  expect_failures = [aws_neptune_cluster.this]
}

run "wrong_new_encryption" {
  command = plan

  state_key = "fixed"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [terraform_data.encryption]
}

run "fixed_still_there" {
  command = apply

  state_key = "fixed"

  assert {
    condition     = aws_neptune_cluster.this.id == run.fixed_first.id && aws_neptune_cluster.this.port == 8182
    error_message = "The refused changes must not have touched the cluster."
  }
}

run "wrong_one_zone" {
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


  expect_failures = [aws_neptune_subnet_group.this]
}

run "wrong_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_sign" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "SIGN_VERIFY" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_other_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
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

run "wrong_name_end" {
  command = plan

  variables {
    name = "graph-"
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name         = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    cluster_name = "graph"
  }

  expect_failures = [var.name]
}

run "wrong_cluster_name_long" {
  command = plan

  variables {
    cluster_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_base_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_digit" {
  command = plan

  variables {
    cluster_name = "1graph"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_hyphens" {
  command = plan

  variables {
    cluster_name = "my--graph"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "t${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "wrong_version_short" {
  command = plan

  variables {
    engine_version = "1.5"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_text" {
  command = plan

  variables {
    engine_version = "1.5.0.x"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_old" {
  command = plan

  variables {
    engine_version = "1.4.8.0"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_older" {
  command = plan

  variables {
    engine_version = "1.3.4.0"
  }

  expect_failures = [var.engine_version]
}

run "wrong_class" {
  command = plan

  variables {
    instance_class = "db.r4.large"
  }

  expect_failures = [var.instance_class]
}

run "wrong_class_t3" {
  command = plan

  variables {
    instance_class = "db.t3.large"
  }

  expect_failures = [var.instance_class]
}

run "wrong_class_m" {
  command = plan

  variables {
    instance_class = "db.m5.large"
  }

  expect_failures = [var.instance_class]
}

run "wrong_instances_none" {
  command = plan

  variables {
    instances = {}
  }

  expect_failures = [var.instances]
}

run "wrong_instances_many" {
  command = plan

  variables {
    instances = { for number in range(17) : "i${number}" => {} }
  }

  expect_failures = [var.instances]
}

run "wrong_instance_null" {
  command = plan

  variables {
    instances = { a = null }
  }

  expect_failures = [var.instances]
}

run "wrong_instance_label" {
  command = plan

  variables {
    instances = { "A_b" = {} }
  }

  expect_failures = [var.instances]
}

run "wrong_instance_class" {
  command = plan

  variables {
    instances = { a = { instance_class = "large" } }
  }

  expect_failures = [var.instances]
}

run "wrong_instance_tier" {
  command = plan

  variables {
    instances = { a = { promotion_tier = 16 } }
  }

  expect_failures = [var.instances]
}

run "wrong_instance_tier_half" {
  command = plan

  variables {
    instances = { a = { promotion_tier = 0.5 } }
  }

  expect_failures = [var.instances]
}

run "wrong_global_burstable" {
  command = plan

  variables {
    instance_class = "db.t3.medium"
    global         = { create = true }
  }

  expect_failures = [var.instances]
}

run "wrong_global_burstable_one" {
  command = plan

  variables {
    instances = { a = {}, b = { instance_class = "db.t4g.medium" } }
    global    = { id = "shop-global" }
  }

  expect_failures = [var.instances]
}

run "wrong_serverless_min" {
  command = plan

  variables {
    serverless = { min_capacity = 0.5 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_max_low" {
  command = plan

  variables {
    serverless = { max_capacity = 2 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_max_high" {
  command = plan

  variables {
    serverless = { max_capacity = 129 }
  }

  expect_failures = [var.serverless]
}

run "wrong_serverless_order" {
  command = plan

  variables {
    serverless = { min_capacity = 8, max_capacity = 4 }
  }

  expect_failures = [var.serverless]
}

run "wrong_scaling_max" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 16 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_max_zero" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 0 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_cpu" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 3, cpu_percent = 95 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_one_instance" {
  command = plan

  variables {
    instances           = { a = {} }
    reader_auto_scaling = { max_readers = 3 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_below_own" {
  command = plan

  variables {
    instances           = { a = {}, b = {}, c = {} }
    reader_auto_scaling = { max_readers = 1 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_scaling_joined" {
  command = plan

  variables {
    global              = { id = "shop-global" }
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 3 }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_endpoints_many" {
  command = plan

  variables {
    endpoints = { for number in range(6) : "e${number}" => { instances = ["a"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_null" {
  command = plan

  variables {
    endpoints = { a = null }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_label" {
  command = plan

  variables {
    endpoints = { "A" = { instances = ["a"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_type" {
  command = plan

  variables {
    endpoints = { a = { type = "writer", instances = ["a"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_both" {
  command = plan

  variables {
    endpoints = { a = { instances = ["a"], excluded_instances = ["b"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_neither" {
  command = plan

  variables {
    endpoints = { a = {} }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_unknown" {
  command = plan

  variables {
    endpoints = { a = { instances = ["9"] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_empty" {
  command = plan

  variables {
    endpoints = { a = { instances = [] } }
  }

  expect_failures = [var.endpoints]
}

run "wrong_endpoint_name_long" {
  command = plan

  variables {
    endpoints = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { instances = ["a"] } }
  }

  expect_failures = [var.cluster_name]
}

run "wrong_subnet_id" {
  command = plan

  variables {
    subnet_ids = ["subnet-1", "subnet-0a1b2c3d"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnet_one" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnet_twice" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d", "subnet-0a1b2c3d"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_security_groups_none" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_security_group_id" {
  command = plan

  variables {
    security_group_ids = ["default"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_security_group_twice" {
  command = plan

  variables {
    security_group_ids = ["sg-0a1b2c3d", "sg-0a1b2c3d"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_port_low" {
  command = plan

  variables {
    port = 1149
  }

  expect_failures = [var.port]
}

run "wrong_port_high" {
  command = plan

  variables {
    port = 65536
  }

  expect_failures = [var.port]
}

run "wrong_public_without_login" {
  command = plan

  variables {
    public_access = true
    iam_login     = false
  }

  expect_failures = [var.public_access]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_key_missing" {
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

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/graph"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_roles_many" {
  command = plan

  variables {
    associated_roles = { for number in range(6) : "r${number}" => "arn:aws:iam::111122223333:role/r${number}" }
  }

  expect_failures = [var.associated_roles]
}

run "wrong_role_arn" {
  command = plan

  variables {
    associated_roles = { load = "graph-load" }
  }

  expect_failures = [var.associated_roles]
}

run "wrong_role_twice" {
  command = plan

  variables {
    associated_roles = { a = "arn:aws:iam::111122223333:role/x", b = "arn:aws:iam::111122223333:role/x" }
  }

  expect_failures = [var.associated_roles]
}

run "wrong_parameter_name" {
  command = plan

  variables {
    parameters = { max_connections = "1" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_log" {
  command = plan

  variables {
    parameters = { neptune_enable_audit_log = "1" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_ssl" {
  command = plan

  variables {
    parameters = { neptune_enforce_ssl = "1" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_null" {
  command = plan

  variables {
    parameters = { neptune_streams = null }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_empty" {
  command = plan

  variables {
    parameters = { neptune_lab_mode = "" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_range" {
  command = plan

  variables {
    parameters = { neptune_streams_expiry_days = "91" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_timeout" {
  command = plan

  variables {
    parameters = { neptune_query_timeout = "9" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_no_number" {
  command = plan

  variables {
    parameters = { neptune_streams = "on" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_dfe" {
  command = plan

  variables {
    parameters = { neptune_dfe_query_engine = "disabled" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_lab_streams" {
  command = plan

  variables {
    parameters = { neptune_lab_mode = "Streams=enabled" }
  }

  expect_failures = [var.parameters]
}

run "wrong_retention_zero" {
  command = plan

  variables {
    backup_retention_days = 0
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_retention_high" {
  command = plan

  variables {
    backup_retention_days = 36
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_backup_format" {
  command = plan

  variables {
    backup_window = "1:00-2:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_backup_short" {
  command = plan

  variables {
    backup_window = "23:45-00:14"
  }

  expect_failures = [var.backup_window]
}

run "wrong_windows_overlap" {
  command = plan

  variables {
    backup_window      = "02:30-03:30"
    maintenance_window = "sun:03:00-sun:04:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_windows_overlap_midnight" {
  command = plan

  variables {
    backup_window      = "00:00-00:30"
    maintenance_window = "sun:23:45-mon:00:15"
  }

  expect_failures = [var.backup_window]
}

run "wrong_windows_backup_inside" {
  command = plan

  variables {
    backup_window      = "04:00-04:30"
    maintenance_window = "sun:03:00-sun:09:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_maintenance_format" {
  command = plan

  variables {
    maintenance_window = "Sun:03:00-Sun:04:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_maintenance_short" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-sun:03:29"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_maintenance_long" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-mon:03:01"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_restore_id" {
  command = plan

  variables {
    restore = { snapshot_id = "my snapshot" }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_null" {
  command = plan

  variables {
    restore = { snapshot_id = null }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_joined" {
  command = plan

  variables {
    restore = { snapshot_id = "graph" }
    global  = { id = "shop-global" }
  }

  expect_failures = [var.restore]
}

run "wrong_global_both" {
  command = plan

  variables {
    global = { create = true, id = "shop-global" }
  }

  expect_failures = [var.global]
}

run "wrong_global_id" {
  command = plan

  variables {
    global = { id = "1-global" }
  }

  expect_failures = [var.global]
}

run "wrong_logs_type" {
  command = plan

  variables {
    logs = { types = ["error"] }
  }

  expect_failures = [var.logs]
}

run "wrong_logs_none" {
  command = plan

  variables {
    logs = { types = [] }
  }

  expect_failures = [var.logs]
}

run "wrong_logs_retention" {
  command = plan

  variables {
    logs = { retention_days = 2 }
  }

  expect_failures = [var.logs]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["disk"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold_key" {
  command = plan

  variables {
    alarms = { thresholds = { disk = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_negative" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = -1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_percent" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 101 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_null" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = null } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_capacity" {
  command = plan

  variables {
    alarms = { thresholds = { capacity = 50 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_credits" {
  command = plan

  variables {
    alarms = { thresholds = { surplus_credits = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alert_null" {
  command = plan

  variables {
    alerts = { a = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_label" {
  command = plan

  variables {
    alerts = { "A_b" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_fifo" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["Failover"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_no_event" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "analytics_on" {
  command = apply

  state_key = "analytics"

  variables {
    analytics_graphs = { fraud = { id = "g-0123456789" } }
  }

  assert {
    condition     = aws_neptunegraph_private_graph_endpoint.analytics["fraud"].graph_identifier == "g-0123456789" && aws_neptunegraph_private_graph_endpoint.analytics["fraud"].vpc_id == "vpc-0a1b2c3d" && aws_neptunegraph_private_graph_endpoint.analytics["fraud"].subnet_ids == toset(var.subnet_ids) && aws_neptunegraph_private_graph_endpoint.analytics["fraud"].vpc_security_group_ids == toset(var.security_group_ids)
    error_message = "The private endpoint must use the network of the cluster."
  }

  assert {
    condition     = output.analytics_arns["fraud"] == "arn:aws:neptune-graph:us-east-1:111122223333:graph/g-0123456789" && output.analytics_endpoints["fraud"] == "g-0123456789.us-east-1.neptune-graph.amazonaws.com" && output.analytics_import_role_arn == null && output.analytics_import_policy_json == null
    error_message = "The outputs must name the graph in the form of AWS, and there is no import role by default."
  }

  assert {
    condition     = jsondecode(output.analytics_reader_policy_json["fraud"]) == { Version = "2012-10-17", Statement = [{ Sid = "ReadAnalyticsGraph", Effect = "Allow", Action = ["neptune-graph:GetEngineStatus", "neptune-graph:GetGraphSummary", "neptune-graph:GetQueryStatus", "neptune-graph:GetStatisticsStatus", "neptune-graph:ListQueries", "neptune-graph:ReadDataViaQuery"], Resource = "arn:aws:neptune-graph:us-east-1:111122223333:graph/g-0123456789" }] }
    error_message = "The reader policy must only read this graph, and must not start it."
  }

  assert {
    condition     = jsondecode(output.analytics_writer_policy_json["fraud"]) == { Version = "2012-10-17", Statement = [{ Sid = "ReadAndWriteAnalyticsGraph", Effect = "Allow", Action = ["neptune-graph:CancelQuery", "neptune-graph:DeleteDataViaQuery", "neptune-graph:GetEngineStatus", "neptune-graph:GetGraphSummary", "neptune-graph:GetQueryStatus", "neptune-graph:GetStatisticsStatus", "neptune-graph:ListQueries", "neptune-graph:ReadDataViaQuery", "neptune-graph:WriteDataViaQuery"], Resource = "arn:aws:neptune-graph:us-east-1:111122223333:graph/g-0123456789" }] }
    error_message = "The writer policy must read and write this graph, and nothing more."
  }
}

run "analytics_public" {
  command = apply

  state_key = "analytics"

  variables {
    analytics_graphs = { fraud = { id = "g-0123456789", private_endpoint = false } }
  }

  assert {
    condition     = length(aws_neptunegraph_private_graph_endpoint.analytics) == 0 && output.analytics_arns["fraud"] == "arn:aws:neptune-graph:us-east-1:111122223333:graph/g-0123456789" && aws_neptune_cluster.this.id == "shop-prod-graph"
    error_message = "A public graph has no private endpoint, and keeps its policies."
  }
}

run "analytics_off" {
  command = apply

  state_key = "analytics"

  assert {
    condition     = length(aws_neptunegraph_private_graph_endpoint.analytics) == 0 && length(output.analytics_arns) == 0 && length(output.analytics_endpoints) == 0 && aws_neptune_cluster.this.id == "shop-prod-graph"
    error_message = "Everything for the graph must go, and the cluster must stay."
  }
}

run "analytics_session" {
  command = apply

  state_key = "analytics_session"

  variables {
    analytics_graphs = { lab = { id = "g-0123456789", type = "session" } }
    analytics_import = { bucket_arn = "arn:aws:s3:::graph-files" }
  }

  assert {
    condition     = contains(jsondecode(output.analytics_reader_policy_json["lab"]).Statement[0].Action, "neptune-graph:StartGraph") && contains(jsondecode(output.analytics_writer_policy_json["lab"]).Statement[0].Action, "neptune-graph:StartGraph") && output.analytics_import_policy_json == null && length(aws_neptunegraph_private_graph_endpoint.analytics) == 1
    error_message = "The apps of a session must be able to start it, and AWS has no import task for one."
  }
}

run "analytics_all" {
  command = apply

  state_key = "analytics_all"

  override_data {
    target = data.aws_subnet.analytics["own"]
    values = { vpc_id = "vpc-0a1b2c3d4e5f60009" }
  }

  variables {
    analytics_graphs = {
      own   = { id = "g-000000000a", subnet_ids = ["subnet-0a1b2c3d4e5f60009"], security_group_ids = ["sg-0a1b2c3d4e5f60009"] }
      nulls = { id = "g-000000000b", type = null, private_endpoint = null, subnet_ids = null, security_group_ids = null }
    }
  }

  assert {
    condition     = aws_neptunegraph_private_graph_endpoint.analytics["own"].vpc_id == "vpc-0a1b2c3d4e5f60009" && aws_neptunegraph_private_graph_endpoint.analytics["own"].subnet_ids == toset(["subnet-0a1b2c3d4e5f60009"]) && aws_neptunegraph_private_graph_endpoint.analytics["own"].vpc_security_group_ids == toset(["sg-0a1b2c3d4e5f60009"]) && aws_neptunegraph_private_graph_endpoint.analytics["nulls"].vpc_id == "vpc-0a1b2c3d" && !contains(jsondecode(output.analytics_reader_policy_json["nulls"]).Statement[0].Action, "neptune-graph:StartGraph")
    error_message = "A graph can have its own network, and null must use the defaults."
  }
}

run "import_on" {
  command = apply

  state_key = "import"

  variables {
    analytics_graphs = { fraud = { id = "g-0123456789" }, lab = { id = "g-9876543210", type = "session" } }
    analytics_import = {
      bucket_arn               = "arn:aws:s3:::graph-files"
      kms_key_arn              = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }
  }

  assert {
    condition     = jsonencode(local.analytics_import_statements) == jsonencode([{ Sid = "ListFiles", Effect = "Allow", Action = ["s3:GetBucketLocation", "s3:ListBucket"], Resource = ["arn:aws:s3:::graph-files"] }, { Sid = "ReadFiles", Effect = "Allow", Action = ["s3:GetObject"], Resource = ["arn:aws:s3:::graph-files/*"] }, { Sid = "DecryptFiles", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"] }])
    error_message = "The role must only read this bucket."
  }

  assert {
    condition     = module.analytics_import_role[0].name == "shop-prod-graph-neptune-analytics-import-us-east-1" && output.analytics_import_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The role must have the name of the standard."
  }

  assert {
    condition     = join(",", jsondecode(output.analytics_import_policy_json).Statement[0].Resource) == "arn:aws:neptune-graph:us-east-1:111122223333:graph/g-0123456789" && jsondecode(output.analytics_import_policy_json).Statement[1].Resource == "arn:aws:neptune-graph:us-east-1:111122223333:import-task/*" && jsondecode(output.analytics_import_policy_json).Statement[2] == { Sid = "PassImportRole", Effect = "Allow", Action = "iam:PassRole", Resource = "arn:aws:iam::111122223333:role/mocked", Condition = { StringEquals = { "iam:PassedToService" = "neptune-graph.amazonaws.com" } } }
    error_message = "The policy must start imports only into the provisioned graph, and pass only this role."
  }
}

run "import_without_key" {
  command = apply

  state_key = "import"

  variables {
    analytics_import = { bucket_arn = "arn:aws:s3:::graph-files" }
  }

  assert {
    condition     = length(local.analytics_import_statements) == 2
    error_message = "Without a key there is no KMS right."
  }
}

run "import_off" {
  command = apply

  state_key = "import"

  assert {
    condition     = length(module.analytics_import_role) == 0 && output.analytics_import_role_arn == null
    error_message = "The role must go."
  }
}

run "analytics_alarms" {
  command = apply

  state_key = "analytics_alarms"

  variables {
    analytics_graphs = { fraud = { id = "g-0123456789" }, my-lab = { id = "g-9876543210", type = "session" } }
    alarms           = { create = true, disabled = ["fraud_storage"], thresholds = { fraud_cpu = 95, my-lab_client_errors = 2, my-lab_storage = 60 } }
  }

  assert {
    condition     = length(setsubtract(["fraud_cpu", "fraud_queued_requests", "fraud_server_errors", "fraud_throttled_requests", "my-lab_client_errors", "my-lab_queued_requests", "my-lab_server_errors", "my-lab_storage", "my-lab_throttled_requests"], keys(output.alarm_arns))) == 0 && length(output.alarm_arns) == 13
    error_message = "Each graph must have its own alarms next to the four of the cluster."
  }

  assert {
    condition     = local.alarms["my-lab_storage"].threshold == 60 && local.alarms["my-lab_storage"].metric_name == "GraphStorageUsagePercent" && local.alarms["my-lab_storage"].dimensions["GraphIdentifier"] == "g-9876543210" && local.alarms["my-lab_storage"].treat_missing_data == "notBreaching" && local.alarms["fraud_queued_requests"].threshold == 0 && local.alarms["cpu"].dimensions["DBClusterIdentifier"] == "shop-prod-graph"
    error_message = "The alarms must watch the graph, stay quiet while a session is stopped, and keep those of the cluster."
  }
}

run "wrong_analytics_china" {
  command = plan

  providers = { aws = aws.china }

  variables {
    kms_key_arn      = null
    encryption       = "aws_key"
    analytics_graphs = { fraud = { id = "g-0123456789" } }
  }

  expect_failures = [aws_neptune_cluster.this]
}

run "wrong_analytics_null" {
  command = plan

  variables {
    analytics_graphs = { a = null }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_label" {
  command = plan

  variables {
    analytics_graphs = { "1a" = { id = "g-0123456789" } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_id_null" {
  command = plan

  variables {
    analytics_graphs = { a = { id = null } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_id_name" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "shop-prod-graph-a" } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_id_arn" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "arn:aws:neptune-graph:us-east-1:111122223333:graph/g-0123456789" } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_id_twice" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789" }, b = { id = "g-0123456789" } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_type" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", type = "serverless" } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_subnets_without_endpoint" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", private_endpoint = false, subnet_ids = ["subnet-0a1b2c3d"] } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_subnet_id" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", subnet_ids = ["subnet-1"] } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_subnets_none" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", subnet_ids = [] } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_subnets_many" {
  command = plan

  variables {
    subnet_ids       = [for number in range(7) : "subnet-0a1b2c3${number}"]
    analytics_graphs = { a = { id = "g-0123456789" } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_subnet_twice" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", subnet_ids = ["subnet-0a1b2c3d", "subnet-0a1b2c3d"] } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_groups_none" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", security_group_ids = [] } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_group_id" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789", security_group_ids = ["x"] } }
  }

  expect_failures = [var.analytics_graphs]
}

run "wrong_analytics_import_bucket" {
  command = plan

  variables {
    analytics_import = { bucket_arn = "graph-files" }
  }

  expect_failures = [var.analytics_import]
}

run "wrong_analytics_import_bucket_path" {
  command = plan

  variables {
    analytics_import = { bucket_arn = "arn:aws:s3:::graph-files/*" }
  }

  expect_failures = [var.analytics_import]
}

run "wrong_analytics_import_key" {
  command = plan

  variables {
    analytics_import = { bucket_arn = "arn:aws:s3:::graph-files", kms_key_arn = "alias/files" }
  }

  expect_failures = [var.analytics_import]
}

run "wrong_analytics_import_policy" {
  command = plan

  variables {
    analytics_import = { bucket_arn = "arn:aws:s3:::graph-files", managed_policy_arns = ["ReadOnlyAccess"] }
  }

  expect_failures = [var.analytics_import]
}

run "wrong_analytics_import_boundary" {
  command = plan

  variables {
    analytics_import = { bucket_arn = "arn:aws:s3:::graph-files", permissions_boundary_arn = "boundary" }
  }

  expect_failures = [var.analytics_import]
}

run "wrong_analytics_alarm_key" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789" } }
    alarms           = { thresholds = { b_cpu = 50 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_analytics_alarm_percent" {
  command = plan

  variables {
    analytics_graphs = { a = { id = "g-0123456789" } }
    alarms           = { thresholds = { a_storage = 101 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_schedule_label" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 5, schedules = { "Day 1" = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_expression" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "0 7 * * *", min = 1, max = 5 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_limits" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 5, max = 1 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_low" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 0, max = 5 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}

run "wrong_schedule_high" {
  command = plan

  variables {
    instances           = { a = {}, b = {} }
    reader_auto_scaling = { max_readers = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 16 } } }
  }

  expect_failures = [var.reader_auto_scaling]
}
