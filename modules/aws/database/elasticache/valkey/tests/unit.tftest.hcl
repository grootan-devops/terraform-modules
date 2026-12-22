mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  # Also serves the key check inside the log-group child.
  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  mock_resource "aws_elasticache_replication_group" {
    defaults = {
      arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:app-dev-cache"
    }
  }

  mock_resource "aws_elasticache_user" {
    defaults = {
      arn = "arn:aws:elasticache:us-east-1:111122223333:user:app-dev-cache-app"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0fedcba9876543210"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/elasticache/app-dev-cache/slow-log"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:app-dev-cache"
    }
  }
}

# The second subnet sits in another AZ, so the Multi-AZ default passes.
override_data {
  target = data.aws_subnet.this["1"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1b"
  }
}

variables {
  application = "app"
  environment = "dev"
  name        = "cache"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network = {
    vpc_id                     = "vpc-0123456789abcdef0"
    subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    ingress_security_group_ids = { app = "sg-0aaaaaaaaaaaaaaaa" }
  }
  access = {
    users = {
      app = {}
    }
  }
}

# ---------------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_elasticache_replication_group.this.replication_group_id == "app-dev-cache" && output.name == "app-dev-cache"
    error_message = "The replication group ID must be the rendered name app-dev-cache."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.engine == "valkey" && aws_elasticache_replication_group.this.engine_version == "9.2" && aws_elasticache_replication_group.this.node_type == "cache.t4g.small"
    error_message = "Defaults must be engine valkey, version 9.2 and node type cache.t4g.small."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.at_rest_encryption_enabled == "true" && aws_elasticache_replication_group.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "At-rest encryption must be on with the checked key ARN from the data source."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.transit_encryption_enabled == true && aws_elasticache_replication_group.this.transit_encryption_mode == "required"
    error_message = "In-transit encryption must be on and required."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.automatic_failover_enabled == true && aws_elasticache_replication_group.this.multi_az_enabled == true
    error_message = "Automatic failover and Multi-AZ must be on by default."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.num_cache_clusters == 2 && aws_elasticache_replication_group.this.cluster_mode == "disabled"
    error_message = "Cluster mode disabled must give one primary plus one replica through num_cache_clusters."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.port == 6379 && aws_elasticache_replication_group.this.network_type == "ipv4" && aws_elasticache_replication_group.this.ip_discovery == "ipv4"
    error_message = "Port 6379 and IPv4 networking are fixed."
  }

  assert {
    condition     = aws_elasticache_parameter_group.this.family == "valkey9" && aws_elasticache_parameter_group.this.name == "app-dev-cache-valkey9"
    error_message = "The parameter group family must be valkey9 and its name must embed the family."
  }

  assert {
    condition     = contains([for parameter in aws_elasticache_parameter_group.this.parameter : "${parameter.name}=${parameter.value}"], "cluster-enabled=no")
    error_message = "cluster-enabled must be no with cluster mode disabled."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.data_tiering_enabled == false
    error_message = "Data tiering must be off for t4g."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.snapshot_retention_limit == 7 && aws_elasticache_replication_group.this.final_snapshot_identifier == "app-dev-cache-final" && aws_elasticache_replication_group.this.snapshot_name == null
    error_message = "Backups must default to 7 days retention and a final snapshot app-dev-cache-final."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.apply_immediately == true && aws_elasticache_replication_group.this.auto_minor_version_upgrade == "true"
    error_message = "Maintenance defaults: apply_immediately true, auto minor upgrades on."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.notification_topic_arn == null
    error_message = "No notification topic by default."
  }

  assert {
    condition     = length(aws_elasticache_replication_group.this.log_delivery_configuration) == 2
    error_message = "Slow and engine logs must be delivered by default."
  }

  assert {
    condition     = length(aws_elasticache_user_group.this) == 1 && aws_elasticache_user_group.this[0].user_group_id == "app-dev-cache" && aws_elasticache_user_group.this[0].engine == "valkey"
    error_message = "One Valkey user group named after the cache must be created."
  }

  assert {
    condition     = aws_elasticache_user.this["app"].user_id == "app-dev-cache-app" && aws_elasticache_user.this["app"].user_name == "app-dev-cache-app" && aws_elasticache_user.this["app"].authentication_mode[0].type == "iam"
    error_message = "The default user must use IAM authentication with user_name equal to user_id."
  }

  assert {
    condition     = aws_elasticache_user.this["app"].access_string == "on ~* -@all +@read"
    error_message = "The default access string must be read-only."
  }

  assert {
    condition     = length(local.alarms) == 0 && length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.tags["Application"] == "app" && aws_elasticache_replication_group.this.tags["Environment"] == "dev" && aws_elasticache_replication_group.this.tags["Name"] == "app-dev-cache" && aws_elasticache_replication_group.this.tags["ManagedBy"] == "Terraform"
    error_message = "The four mandatory tags must be set."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "kms_key_arn output must echo the checked key ARN."
  }
}

# B4 environment label: prod changes only the labels (names and the Environment tag).
run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_elasticache_replication_group.this.replication_group_id == "app-prod-cache" && aws_elasticache_replication_group.this.tags["Environment"] == "prod" && output.name == "app-prod-cache"
    error_message = "prod must change the rendered name and the Environment tag."
  }

  assert {
    condition = alltrue([
      aws_elasticache_replication_group.this.engine == "valkey",
      aws_elasticache_replication_group.this.engine_version == "9.2",
      aws_elasticache_replication_group.this.node_type == "cache.t4g.small",
      aws_elasticache_replication_group.this.at_rest_encryption_enabled == "true",
      aws_elasticache_replication_group.this.transit_encryption_enabled == true,
      aws_elasticache_replication_group.this.transit_encryption_mode == "required",
      aws_elasticache_replication_group.this.automatic_failover_enabled == true,
      aws_elasticache_replication_group.this.multi_az_enabled == true,
      aws_elasticache_replication_group.this.num_cache_clusters == 2,
      aws_elasticache_replication_group.this.cluster_mode == "disabled",
      aws_elasticache_replication_group.this.port == 6379,
      aws_elasticache_replication_group.this.data_tiering_enabled == false,
      aws_elasticache_replication_group.this.snapshot_retention_limit == 7,
      aws_elasticache_replication_group.this.final_snapshot_identifier == "app-prod-cache-final",
      aws_elasticache_replication_group.this.apply_immediately == true,
      aws_elasticache_replication_group.this.auto_minor_version_upgrade == "true",
      aws_elasticache_replication_group.this.notification_topic_arn == null,
      length(aws_elasticache_replication_group.this.log_delivery_configuration) == 2,
      aws_elasticache_parameter_group.this.family == "valkey9",
      aws_elasticache_user.this["app"].access_string == "on ~* -@all +@read",
      aws_elasticache_user.this["app"].authentication_mode[0].type == "iam",
      length(aws_vpc_security_group_ingress_rule.sg) == 1,
      length(local.alarms) == 0,
    ])
    error_message = "prod must use the same settings as the defaults run."
  }

  assert {
    condition     = output.kms_key_arn == run.defaults.kms_key_arn && output.port == run.defaults.port && output.alarm_arns == run.defaults.alarm_arns
    error_message = "prod outputs must match the defaults run apart from labels."
  }
}

run "outputs_cluster_mode_disabled" {
  command = apply

  assert {
    condition     = output.endpoint == aws_elasticache_replication_group.this.primary_endpoint_address && output.reader_endpoint == aws_elasticache_replication_group.this.reader_endpoint_address
    error_message = "Cluster mode disabled: endpoint is the primary endpoint and reader_endpoint the reader endpoint."
  }

  assert {
    condition     = output.port == 6379 && output.autoscaling_resource_id == null && output.kms_key_arn != null
    error_message = "port must be 6379, autoscaling_resource_id null with cluster mode disabled, kms_key_arn never null."
  }

  assert {
    condition     = output.user_group_id == "app-dev-cache" && output.user_ids == { app = "app-dev-cache-app" } && output.security_group_id == "sg-0fedcba9876543210"
    error_message = "user_group_id, user_ids and security_group_id outputs are wrong."
  }

  assert {
    condition     = output.subnet_group_name == "app-dev-cache" && output.parameter_group_name == "app-dev-cache-valkey9"
    error_message = "Subnet and parameter group names are wrong."
  }

  assert {
    condition     = keys(output.log_group_arns) == ["engine_log", "slow_log"] && output.log_group_names["slow_log"] == "/aws/vendedlogs/elasticache/app-dev-cache/slow-log"
    error_message = "Log group outputs must be keyed slow_log and engine_log."
  }
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Name = "caller-name", ManagedBy = "someone", team = "core" }
  }

  assert {
    condition     = aws_elasticache_replication_group.this.tags["Name"] == "app-dev-cache" && aws_elasticache_replication_group.this.tags["ManagedBy"] == "Terraform" && aws_elasticache_replication_group.this.tags["team"] == "core"
    error_message = "Caller tags merge first; mandatory tags win."
  }

  assert {
    condition     = aws_security_group.this.tags["Name"] == "app-dev-cache-sg" && aws_security_group.this.tags["team"] == "core"
    error_message = "The security group overrides only Name."
  }

  assert {
    condition     = aws_elasticache_subnet_group.this.tags["team"] == "core" && aws_elasticache_parameter_group.this.tags["team"] == "core" && aws_elasticache_user.this["app"].tags["team"] == "core" && aws_elasticache_user_group.this[0].tags["team"] == "core"
    error_message = "Caller tags must reach every taggable resource."
  }
}

run "long_name" {
  command = plan

  variables {
    application = "orders"
    environment = "staging"
    name        = "session-cache-for-checkout-service"
    access = {
      users = { reporting-reader = {} }
    }
  }

  assert {
    condition     = length(aws_elasticache_replication_group.this.replication_group_id) == 40 && !endswith(aws_elasticache_replication_group.this.replication_group_id, "-") && !strcontains(aws_elasticache_replication_group.this.replication_group_id, "--")
    error_message = "Long names must truncate to exactly 40 characters without a trailing or double hyphen."
  }

  assert {
    condition     = startswith(aws_elasticache_replication_group.this.replication_group_id, "orders-staging-session-cache-for-c-") && aws_elasticache_replication_group.this.replication_group_id == "orders-staging-session-cache-for-c-${substr(md5("orders-staging-session-cache-for-checkout-service"), 0, 5)}"
    error_message = "Truncation keeps a 34-character prefix plus - and a 5-character MD5."
  }

  assert {
    condition     = length(aws_elasticache_user.this["reporting-reader"].user_id) <= 40 && !strcontains(aws_elasticache_user.this["reporting-reader"].user_id, "--")
    error_message = "User IDs must be at most 40 characters."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.tags["Name"] == "orders-staging-session-cache-for-checkout-service"
    error_message = "The Name tag keeps the full rendered name."
  }
}

run "cluster_mode_enabled" {
  command = apply

  variables {
    topology = { cluster_mode = "enabled", shards = 3, replicas_per_shard = 2 }
  }

  assert {
    condition     = aws_elasticache_replication_group.this.num_node_groups == 3 && aws_elasticache_replication_group.this.replicas_per_node_group == 2 && aws_elasticache_replication_group.this.cluster_mode == "enabled"
    error_message = "Cluster mode enabled must set num_node_groups and replicas_per_node_group."
  }

  assert {
    condition     = contains([for parameter in aws_elasticache_parameter_group.this.parameter : "${parameter.name}=${parameter.value}"], "cluster-enabled=yes")
    error_message = "cluster-enabled must be yes with cluster mode enabled."
  }

  assert {
    condition     = output.endpoint == aws_elasticache_replication_group.this.configuration_endpoint_address && output.reader_endpoint == null
    error_message = "Cluster mode enabled: endpoint is the configuration endpoint and reader_endpoint null."
  }

  assert {
    condition     = output.autoscaling_resource_id == "replication-group/${aws_elasticache_replication_group.this.id}"
    error_message = "autoscaling_resource_id must be replication-group/<id>."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.automatic_failover_enabled == true
    error_message = "Cluster mode enabled always has automatic failover."
  }
}

run "iam_users_connect_policy" {
  command = apply

  variables {
    access = {
      users = {
        reader = {}
        writer = { access_string = "on ~app:* +@all -@dangerous" }
        legacy = { authentication = "password", password_version = 1 }
      }
    }
    user_passwords = { legacy = "Correct-Horse-Battery-9" }
  }

  assert {
    condition     = length(jsondecode(output.connect_policy_json).Statement[0].Resource) == 3
    error_message = "connect_policy_json must name the replication group and the two IAM users only."
  }

  assert {
    condition     = jsondecode(output.connect_policy_json).Statement[0].Action == ["elasticache:Connect"] && !strcontains(output.connect_policy_json, "*")
    error_message = "connect_policy_json must grant only elasticache:Connect with no wildcard."
  }

  assert {
    condition     = contains(jsondecode(output.connect_policy_json).Statement[0].Resource, aws_elasticache_replication_group.this.arn)
    error_message = "connect_policy_json must include the replication group ARN."
  }

  assert {
    condition     = length(aws_elasticache_user_group.this[0].user_ids) == 3 && length(output.user_arns) == 3
    error_message = "All three users must join the user group."
  }
}

run "password_users" {
  command = plan

  variables {
    access = {
      users = {
        app = { authentication = "password", password_version = 2, access_string = "on ~* +@all" }
      }
    }
    user_passwords = { app = "Correct-Horse-Battery-9" }
  }

  assert {
    condition     = aws_elasticache_user.this["app"].passwords_wo == null && aws_elasticache_user.this["app"].passwords_wo_version == 2
    error_message = "The password must go to the write-only argument (null in plan) with its version."
  }

  assert {
    condition     = length(aws_elasticache_user.this["app"].authentication_mode) == 0 && aws_elasticache_user.this["app"].passwords == null
    error_message = "Password users must not set authentication_mode or the stored passwords argument."
  }

  assert {
    condition     = output.connect_policy_json == null
    error_message = "connect_policy_json must be null without IAM users."
  }
}

run "existing_user_group" {
  command = plan

  variables {
    access = { user_group_id = "shared-valkey-group" }
  }

  assert {
    condition     = length(aws_elasticache_user.this) == 0 && length(aws_elasticache_user_group.this) == 0
    error_message = "No user or user group may be created with access.user_group_id."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.user_group_ids == toset(["shared-valkey-group"]) && output.user_group_id == "shared-valkey-group"
    error_message = "The supplied user group must be attached."
  }

  assert {
    condition     = output.user_ids == {} && output.user_arns == {} && output.connect_policy_json == null
    error_message = "User outputs must be empty with access.user_group_id."
  }
}

run "logging_off" {
  command = plan

  variables {
    logging = { slow_log = false, engine_log = false }
  }

  assert {
    condition     = length(aws_elasticache_replication_group.this.log_delivery_configuration) == 0 && output.log_group_arns == {} && output.log_group_names == {}
    error_message = "No log group and no log delivery when both log types are off."
  }
}

run "logging_on" {
  command = plan

  variables {
    logging = { slow_log = true, engine_log = false, log_format = "text", retention_in_days = 90 }
  }

  assert {
    condition     = length(aws_elasticache_replication_group.this.log_delivery_configuration) == 1
    error_message = "Only the slow log must be delivered."
  }

  assert {
    condition = alltrue([
      for delivery in aws_elasticache_replication_group.this.log_delivery_configuration :
      delivery.log_type == "slow-log" && delivery.log_format == "text" && delivery.destination_type == "cloudwatch-logs" && delivery.destination == "/aws/vendedlogs/elasticache/app-dev-cache/slow-log"
    ])
    error_message = "The slow log must go to its vended-logs log group in text format."
  }

  assert {
    condition     = keys(local.log_types) == ["slow_log"]
    error_message = "Only the slow_log log-group child must be called."
  }

  assert {
    condition     = local.log_producers.delivery.service == "delivery.logs.amazonaws.com" && local.log_producers.delivery.source_accounts == ["111122223333"] && local.log_producers.delivery.source_arns == ["arn:aws:logs:us-east-1:111122223333:*"]
    error_message = "The log group resource policy must allow delivery.logs.amazonaws.com scoped to the caller's account and Region."
  }

  assert {
    condition     = module.log_group["slow_log"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The slow log group must be encrypted with kms_key_arn."
  }
}

run "backup_custom" {
  command = plan

  variables {
    backup = {
      retention_days        = 14
      window                = "03:00-04:00"
      final_snapshot_name   = "app-dev-cache-last"
      restore_snapshot_name = "app-dev-cache-seed"
    }
  }

  assert {
    condition     = aws_elasticache_replication_group.this.snapshot_retention_limit == 14 && aws_elasticache_replication_group.this.snapshot_window == "03:00-04:00"
    error_message = "Retention and window must follow backup."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.final_snapshot_identifier == "app-dev-cache-last" && aws_elasticache_replication_group.this.snapshot_name == "app-dev-cache-seed"
    error_message = "Final and restore snapshot names must follow backup."
  }
}

run "final_snapshot_off" {
  command = plan

  variables {
    backup = { final_snapshot = false }
  }

  assert {
    condition     = aws_elasticache_replication_group.this.final_snapshot_identifier == null
    error_message = "No final snapshot when backup.final_snapshot = false."
  }
}

run "alarms_on" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = length(local.alarms) == 18
    error_message = "Nine kinds with a default threshold times two nodes must give 18 alarms."
  }

  assert {
    condition     = !contains(keys(local.alarms), "evictions_001") && !contains(keys(local.alarms), "curr_connections_001")
    error_message = "evictions and curr_connections need a threshold before they exist."
  }

  assert {
    condition     = local.alarms["cpu_utilization_001"].dimensions == { CacheClusterId = "app-dev-cache-001", CacheNodeId = "0001" } && local.alarms["cpu_utilization_002"].dimensions.CacheClusterId == "app-dev-cache-002"
    error_message = "Alarm dimensions must name each member cluster and node 0001."
  }

  assert {
    condition     = local.alarms["cpu_utilization_001"].threshold == 90 && local.alarms["freeable_memory_001"].threshold == 104857600 && local.alarms["freeable_memory_001"].comparison_operator == "LessThanThreshold"
    error_message = "Default thresholds and operators are wrong."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/ElastiCache" && alarm.treat_missing_data == "notBreaching" && alarm.period == 60 && alarm.evaluation_periods == 5 && alarm.datapoints_to_alarm == 5])
    error_message = "Every alarm uses AWS/ElastiCache, notBreaching and 5 of 5 one-minute periods."
  }

  assert {
    condition     = length(output.alarm_arns) == 18
    error_message = "alarm_arns must hold one entry per alarm."
  }
}

run "alarms_thresholds_and_disabled" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["cpu_utilization", "replication_lag"]
      thresholds    = { evictions = 100, engine_cpu_utilization = 75 }
    }
  }

  assert {
    condition     = contains(keys(local.alarms), "evictions_001") && local.alarms["evictions_001"].threshold == 100
    error_message = "A threshold must turn evictions on."
  }

  assert {
    condition     = !contains(keys(local.alarms), "cpu_utilization_001") && !contains(keys(local.alarms), "replication_lag_002")
    error_message = "Disabled kinds must not create alarms."
  }

  assert {
    condition     = local.alarms["engine_cpu_utilization_002"].threshold == 75
    error_message = "thresholds must override the default."
  }
}

run "alarms_threshold_single_key" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      thresholds    = { cpu_utilization = 80, cpu_utilization_002 = 60, evictions_001 = 10 }
    }
  }

  assert {
    condition     = local.alarms["cpu_utilization_002"].threshold == 60 && local.alarms["cpu_utilization_001"].threshold == 80
    error_message = "A key threshold must win over its kind threshold and leave the other nodes on the kind value."
  }

  assert {
    condition     = contains(keys(local.alarms), "evictions_001") && local.alarms["evictions_001"].threshold == 10 && !contains(keys(local.alarms), "evictions_002")
    error_message = "A key threshold must turn evictions on for that node only."
  }

  assert {
    condition     = length(local.alarms) == 19
    error_message = "18 default alarms plus evictions_001 must give 19."
  }
}

run "alarms_threshold_single_key_cluster_mode_enabled" {
  command = plan

  variables {
    topology = { cluster_mode = "enabled", shards = 2, replicas_per_shard = 1 }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      thresholds    = { engine_cpu_utilization_0002_002 = 70 }
    }
  }

  assert {
    condition     = local.alarms["engine_cpu_utilization_0002_002"].threshold == 70 && local.alarms["engine_cpu_utilization_0002_001"].threshold == local.alarm_kinds.engine_cpu_utilization.threshold
    error_message = "With cluster mode enabled a key threshold must change only that node's alarm."
  }
}

run "alarms_disabled_single_key" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["cpu_utilization_001", "replication_lag"]
    }
  }

  assert {
    condition     = !contains(keys(local.alarms), "cpu_utilization_001") && contains(keys(local.alarms), "cpu_utilization_002")
    error_message = "A disabled key must skip only that node's alarm."
  }

  assert {
    condition     = length(local.alarms) == 15 && length([for key in keys(local.alarms) : key if startswith(key, "replication_lag_")]) == 0
    error_message = "18 alarms minus one key and the two replication_lag alarms must leave 15."
  }
}

run "alarms_disabled_single_key_cluster_mode_enabled" {
  command = plan

  variables {
    topology = { cluster_mode = "enabled", shards = 2, replicas_per_shard = 1 }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["cpu_utilization_0002_002"]
    }
  }

  assert {
    condition     = length(local.alarms) == 35 && !contains(keys(local.alarms), "cpu_utilization_0002_002") && contains(keys(local.alarms), "cpu_utilization_0002_001")
    error_message = "With cluster mode enabled a disabled key must skip only that node's alarm."
  }
}

run "alarms_cluster_mode_enabled" {
  command = plan

  variables {
    topology = { cluster_mode = "enabled", shards = 2, replicas_per_shard = 1 }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = length(local.alarms) == 36 && contains(keys(local.alarms), "cpu_utilization_0002_002")
    error_message = "Cluster mode enabled keys are <kind>_<shard>_<node>: 9 kinds times 4 nodes."
  }

  assert {
    condition     = local.alarms["cpu_utilization_0002_002"].dimensions.CacheClusterId == "app-dev-cache-0002-002"
    error_message = "Member cluster IDs with cluster mode enabled are <id>-SSSS-NNN."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_actions]
}

run "security_group_rules" {
  command = plan

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_security_group_ids    = { api = "sg-0aaaaaaaaaaaaaaaa", worker = "sg-0bbbbbbbbbbbbbbbb" }
      ingress_cidr_ipv4             = { office = "10.20.0.0/16" }
      additional_security_group_ids = ["sg-0cccccccccccccccc"]
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.sg) == 2 && aws_vpc_security_group_ingress_rule.sg["worker"].referenced_security_group_id == "sg-0bbbbbbbbbbbbbbbb"
    error_message = "One standalone ingress rule per client security group."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.cidr) == 1 && aws_vpc_security_group_ingress_rule.cidr["office"].cidr_ipv4 == "10.20.0.0/16"
    error_message = "One standalone ingress rule per CIDR."
  }

  assert {
    condition = alltrue([
      for rule in concat(values(aws_vpc_security_group_ingress_rule.sg), values(aws_vpc_security_group_ingress_rule.cidr), [aws_vpc_security_group_ingress_rule.self, aws_vpc_security_group_egress_rule.self]) :
      rule.ip_protocol == "tcp" && rule.from_port == 6379 && rule.to_port == 6379
    ])
    error_message = "Every rule must be TCP 6379 only."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.self.referenced_security_group_id == aws_security_group.this.id && aws_vpc_security_group_egress_rule.self.referenced_security_group_id == aws_security_group.this.id
    error_message = "Self rules must reference the module security group."
  }

  assert {
    condition     = aws_elasticache_replication_group.this.security_group_ids == toset(["sg-0fedcba9876543210", "sg-0cccccccccccccccc"])
    error_message = "The cache must use the module security group plus the additional groups."
  }
}

run "no_ingress_is_allowed" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.sg) == 0 && length(aws_vpc_security_group_ingress_rule.cidr) == 0
    error_message = "With both ingress maps empty only the self rules exist."
  }
}

run "notification_topic" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:cache-events"
  }

  assert {
    condition     = aws_elasticache_replication_group.this.notification_topic_arn == "arn:aws:sns:us-east-1:111122223333:cache-events"
    error_message = "notification_topic_arn must be passed through."
  }
}

run "durability_sync" {
  command = plan

  variables {
    node_type  = "cache.r7g.large"
    topology   = { cluster_mode = "enabled", shards = 2, replicas_per_shard = 1 }
    durability = "sync"
  }

  assert {
    condition     = aws_elasticache_replication_group.this.durability == "sync"
    error_message = "durability must be set."
  }
}

run "durability_disabled" {
  command = plan

  variables {
    topology   = { cluster_mode = "enabled", shards = 1, replicas_per_shard = 1 }
    durability = "disabled"
  }

  assert {
    condition     = aws_elasticache_replication_group.this.durability == "disabled"
    error_message = "durability = disabled needs only cluster mode enabled and Valkey 9."
  }
}

run "data_tiering" {
  command = plan

  variables {
    node_type = "cache.r6gd.xlarge"
  }

  assert {
    condition     = aws_elasticache_replication_group.this.data_tiering_enabled == true
    error_message = "r6gd nodes need data tiering."
  }
}

run "engine_8" {
  command = plan

  variables {
    engine_version = "8.1"
  }

  assert {
    condition     = aws_elasticache_parameter_group.this.family == "valkey8" && aws_elasticache_parameter_group.this.name == "app-dev-cache-valkey8"
    error_message = "Valkey 8.1 must use family valkey8."
  }
}

run "engine_7" {
  command = plan

  variables {
    engine_version = "7.2"
  }

  assert {
    condition     = aws_elasticache_parameter_group.this.family == "valkey7"
    error_message = "Valkey 7.2 must use family valkey7."
  }
}

run "kms_key_id_form" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  assert {
    condition     = aws_elasticache_replication_group.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "A key ID must resolve to the key ARN for ElastiCache and the output."
  }
}

run "custom_parameters" {
  command = plan

  variables {
    parameters = { "maxmemory-policy" = "allkeys-lru", "reserved-memory-percent" = "30" }
  }

  assert {
    condition     = length(aws_elasticache_parameter_group.this.parameter) == 3 && contains([for parameter in aws_elasticache_parameter_group.this.parameter : "${parameter.name}=${parameter.value}"], "maxmemory-policy=allkeys-lru")
    error_message = "Custom parameters plus cluster-enabled must be set."
  }
}

run "single_node_without_ha" {
  command = plan

  variables {
    ha       = { multi_az = false }
    topology = { replicas_per_shard = 0 }
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0"]
    }
  }

  assert {
    condition     = aws_elasticache_replication_group.this.num_cache_clusters == 1 && aws_elasticache_replication_group.this.automatic_failover_enabled == false && aws_elasticache_replication_group.this.multi_az_enabled == false
    error_message = "A single node without HA has no failover and no Multi-AZ."
  }
}

run "maintenance_window_wraps_week" {
  command = plan

  variables {
    maintenance = { window = "sat:23:30-sun:00:30", apply_immediately = false, auto_minor_version_upgrade = false }
  }

  assert {
    condition     = aws_elasticache_replication_group.this.maintenance_window == "sat:23:30-sun:00:30" && aws_elasticache_replication_group.this.apply_immediately == false && aws_elasticache_replication_group.this.auto_minor_version_upgrade == "false"
    error_message = "Maintenance settings must be passed through."
  }
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: identity and tags (V1 to V3)
# ---------------------------------------------------------------------------------------------------

run "v1_environment_not_allowed" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "v2_application_uppercase" {
  command = plan

  variables {
    application = "Orders"
  }

  expect_failures = [var.application]
}

run "v2_application_starts_with_digit" {
  command = plan

  variables {
    application = "1orders"
  }

  expect_failures = [var.application]
}

run "v2_name_double_hyphen" {
  command = plan

  variables {
    name = "session--cache"
  }

  expect_failures = [var.name]
}

run "v2_rendered_name_too_long" {
  command = plan

  variables {
    name = join("-", [for index in range(40) : "abcd"])
  }

  expect_failures = [var.name]
}

run "v3_too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "v3_reserved_tag_prefix" {
  command = plan

  variables {
    tags = { "aws:owner" = "x" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: KMS (V20)
# ---------------------------------------------------------------------------------------------------

run "v20_kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/cache"
  }

  expect_failures = [var.kms_key_arn]
}

run "v20_kms_aws_managed_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/aws/elasticache"
  }

  expect_failures = [var.kms_key_arn]
}

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "v20_kms_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "v20_kms_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "v20_kms_rsa" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "v20_kms_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "v20_kms_other_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "000000000000"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "v20_kms_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

# ---------------------------------------------------------------------------------------------------
# Negative runs: engine, node type, topology, HA (V4 to V8)
# ---------------------------------------------------------------------------------------------------

run "v4_engine_version_redis_era" {
  command = plan

  variables {
    engine_version = "6.2"
  }

  expect_failures = [var.engine_version]
}

run "v4_engine_version_patch" {
  command = plan

  variables {
    engine_version = "8.0.1"
  }

  expect_failures = [var.engine_version]
}

run "v5_node_type_no_encryption" {
  command = plan

  variables {
    node_type = "cache.t2.micro"
  }

  expect_failures = [var.node_type]
}

run "v5_node_type_i8ge" {
  command = plan

  variables {
    node_type = "cache.i8ge.large"
  }

  expect_failures = [var.node_type]
}

run "v5_node_type_malformed" {
  command = plan

  variables {
    node_type = "r7g.large"
  }

  expect_failures = [var.node_type]
}

run "v6_too_many_replicas" {
  command = plan

  variables {
    topology = { replicas_per_shard = 6 }
  }

  expect_failures = [var.topology]
}

run "v6_zero_shards" {
  command = plan

  variables {
    topology = { cluster_mode = "enabled", shards = 0 }
  }

  expect_failures = [var.topology]
}

run "v6_cluster_mode_compatible" {
  command = plan

  variables {
    topology = { cluster_mode = "compatible" }
  }

  expect_failures = [var.topology]
}

run "v7_cluster_mode_disabled_with_shards" {
  command = plan

  variables {
    topology = { shards = 2 }
  }

  expect_failures = [var.topology]
}

run "v8_multi_az_without_replicas" {
  command = plan

  variables {
    topology = { replicas_per_shard = 0 }
  }

  expect_failures = [var.ha]
}

run "v8_multi_az_one_subnet" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "v8_multi_az_subnets_same_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: durability and parameters (V9, V10)
# ---------------------------------------------------------------------------------------------------

run "v9_durability_cluster_mode_disabled" {
  command = plan

  variables {
    node_type  = "cache.r7g.large"
    durability = "sync"
  }

  expect_failures = [var.durability]
}

run "v9_durability_valkey_8" {
  command = plan

  variables {
    engine_version = "8.2"
    node_type      = "cache.r7g.large"
    topology       = { cluster_mode = "enabled" }
    durability     = "sync"
  }

  expect_failures = [var.durability]
}

run "v9_durability_t4g" {
  command = plan

  variables {
    topology   = { cluster_mode = "enabled" }
    durability = "sync"
  }

  expect_failures = [var.durability]
}

run "v9_durability_unknown_value" {
  command = plan

  variables {
    topology   = { cluster_mode = "enabled" }
    durability = "strong"
  }

  expect_failures = [var.durability]
}

run "v10_parameters_cluster_enabled" {
  command = plan

  variables {
    parameters = { "cluster-enabled" = "yes" }
  }

  expect_failures = [var.parameters]
}

run "v10_parameters_empty_value" {
  command = plan

  variables {
    parameters = { "maxmemory-policy" = "" }
  }

  expect_failures = [var.parameters]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: access and passwords (V11 to V13)
# ---------------------------------------------------------------------------------------------------

run "v11_access_both" {
  command = plan

  variables {
    access = { user_group_id = "shared-group", users = { app = {} } }
  }

  expect_failures = [var.access]
}

run "v11_access_neither" {
  command = plan

  variables {
    access = {}
  }

  expect_failures = [var.access]
}

run "v11_access_bad_user_key" {
  command = plan

  variables {
    access = { users = { App_User = {} } }
  }

  expect_failures = [var.access]
}

run "v11_access_user_key_too_long" {
  command = plan

  variables {
    access = { users = { abcdefghijklmnopqrstuvwxy = {} } }
  }

  expect_failures = [var.access]
}

run "v11_access_bad_authentication" {
  command = plan

  variables {
    access = { users = { app = { authentication = "no-password-required" } } }
  }

  expect_failures = [var.access]
}

run "v11_access_password_without_version" {
  command = plan

  variables {
    access         = { users = { app = { authentication = "password" } } }
    user_passwords = { app = "Correct-Horse-Battery-9" }
  }

  expect_failures = [var.access]
}

run "v11_access_version_on_iam_user" {
  command = plan

  variables {
    access = { users = { app = { password_version = 1 } } }
  }

  expect_failures = [var.access]
}

run "v11_access_too_many_users" {
  command = plan

  variables {
    access = { users = { for index in range(101) : "user${index}" => {} } }
  }

  expect_failures = [var.access]
}

run "v11_access_bad_user_group_id" {
  command = plan

  variables {
    access = { user_group_id = "shared--group" }
  }

  expect_failures = [var.access]
}

run "v12_access_string_off" {
  command = plan

  variables {
    access = { users = { app = { access_string = "off ~* +@all" } } }
  }

  expect_failures = [var.access]
}

run "v13_password_too_short" {
  command = plan

  variables {
    access         = { users = { app = { authentication = "password", password_version = 1 } } }
    user_passwords = { app = "short-pass" }
  }

  expect_failures = [var.user_passwords]
}

run "v13_password_forbidden_character" {
  command = plan

  variables {
    access         = { users = { app = { authentication = "password", password_version = 1 } } }
    user_passwords = { app = "Correct-Horse@Battery-9" }
  }

  expect_failures = [var.user_passwords]
}

run "v13_password_for_unknown_user" {
  command = plan

  variables {
    user_passwords = { app = "Correct-Horse-Battery-9" }
  }

  expect_failures = [var.user_passwords]
}

run "v13_password_user_without_password" {
  command = plan

  variables {
    access = { users = { app = { authentication = "password", password_version = 1 } } }
  }

  expect_failures = [var.user_passwords]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: logging, backup, maintenance (V14 to V16)
# ---------------------------------------------------------------------------------------------------

run "v14_log_format_xml" {
  command = plan

  variables {
    logging = { log_format = "xml" }
  }

  expect_failures = [var.logging]
}

run "v14_log_retention_invalid" {
  command = plan

  variables {
    logging = { retention_in_days = 2 }
  }

  expect_failures = [var.logging]
}

run "v15_backup_retention_zero" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "v15_backup_retention_36" {
  command = plan

  variables {
    backup = { retention_days = 36 }
  }

  expect_failures = [var.backup]
}

run "v15_backup_window_malformed" {
  command = plan

  variables {
    backup = { window = "25:00-26:00" }
  }

  expect_failures = [var.backup]
}

run "v15_backup_window_too_short" {
  command = plan

  variables {
    backup = { window = "03:00-03:30" }
  }

  expect_failures = [var.backup]
}

run "v15_backup_same_final_and_restore_name" {
  command = plan

  variables {
    backup = { final_snapshot_name = "app-snap", restore_snapshot_name = "app-snap" }
  }

  expect_failures = [var.backup]
}

run "v15_backup_bad_snapshot_name" {
  command = plan

  variables {
    backup = { restore_snapshot_name = "1-snapshot" }
  }

  expect_failures = [var.backup]
}

run "v15_backup_final_name_without_final_snapshot" {
  command = plan

  variables {
    backup = { final_snapshot = false, final_snapshot_name = "app-last" }
  }

  expect_failures = [var.backup]
}

run "v16_maintenance_window_malformed" {
  command = plan

  variables {
    maintenance = { window = "sunday:05:00-sunday:06:00" }
  }

  expect_failures = [var.maintenance]
}

run "v16_maintenance_window_too_short" {
  command = plan

  variables {
    maintenance = { window = "sun:05:00-sun:05:30" }
  }

  expect_failures = [var.maintenance]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: notification topic (V17)
# ---------------------------------------------------------------------------------------------------

run "v17_notification_not_sns" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sqs:us-east-1:111122223333:cache-events"
  }

  expect_failures = [var.notification_topic_arn]
}

run "v17_notification_fifo" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:cache-events.fifo"
  }

  expect_failures = [var.notification_topic_arn]
}

run "v17_notification_other_account" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:000000000000:cache-events"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "v17_notification_other_region" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:eu-west-1:111122223333:cache-events"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: network (V18)
# ---------------------------------------------------------------------------------------------------

run "v18_cidr_open_to_world" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { anywhere = "0.0.0.0/0" }
    }
  }

  expect_failures = [var.network]
}

run "v18_cidr_any_slash_zero" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { wide = "10.0.0.0/0" }
    }
  }

  expect_failures = [var.network]
}

run "v18_cidr_ipv6_rejected" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { v6 = "2001:db8::/32" }
    }
  }

  expect_failures = [var.network]
}

run "v18_bad_security_group_id" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0123456789abcdef0"
      subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_security_group_ids = { app = "app-clients" }
    }
  }

  expect_failures = [var.network]
}

run "v18_bad_additional_security_group_id" {
  command = plan

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      additional_security_group_ids = ["sg-xyz"]
    }
  }

  expect_failures = [var.network]
}

run "v18_bad_vpc_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-12"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "v18_bad_subnet_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "sn-1"]
    }
  }

  expect_failures = [var.network]
}

run "v18_duplicate_subnets" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "v18_subnet_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0fffffffffffffff0"
      availability_zone = "us-east-1b"
    }
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

# ---------------------------------------------------------------------------------------------------
# Negative runs: alarms (V19)
# ---------------------------------------------------------------------------------------------------

run "v19_alarm_unknown_threshold_kind" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu = 80 } }
  }

  expect_failures = [var.alarms]
}

run "v19_alarm_unknown_disabled_kind" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["memory"] }
  }

  expect_failures = [var.alarms]
}

# Default topology has nodes 001 and 002 only.
run "v19_alarm_disabled_key_unknown_node" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["cpu_utilization_003"] }
  }

  expect_failures = [var.alarms]
}

# A cluster-mode-enabled key is not a key of a cluster-mode-disabled topology.
run "v19_alarm_disabled_key_wrong_topology" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["cpu_utilization_0001_001"] }
  }

  expect_failures = [var.alarms]
}

# Default topology has nodes 001 and 002 only.
run "v19_alarm_threshold_key_unknown_node" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu_utilization_003 = 80 } }
  }

  expect_failures = [var.alarms]
}

# A cluster-mode-enabled key is not a key of a cluster-mode-disabled topology.
run "v19_alarm_threshold_key_wrong_topology" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu_utilization_0001_001 = 80 } }
  }

  expect_failures = [var.alarms]
}

# A cluster-mode-disabled key is not a key of a cluster-mode-enabled topology.
run "v19_alarm_threshold_key_wrong_topology_cluster_mode_enabled" {
  command = plan

  variables {
    topology = { cluster_mode = "enabled", shards = 2, replicas_per_shard = 1 }
    alarms   = { create = true, thresholds = { cpu_utilization_001 = 80 } }
  }

  expect_failures = [var.alarms]
}

run "v19_alarm_bad_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "ops-alerts" }
  }

  expect_failures = [var.alarms]
}

run "v19_alarm_negative_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { evictions = -1 } }
  }

  expect_failures = [var.alarms]
}
