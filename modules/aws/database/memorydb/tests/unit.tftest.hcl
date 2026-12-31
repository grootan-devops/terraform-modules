variables {
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine_version     = "7.3"
  node_type          = "db.r7g.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  users              = { app = { access_string = "on ~orders:* resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info" } }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:us-east-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "frankfurt"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:eu-central-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.eu-central-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:eu-central-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws-cn:memorydb:cn-north-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.cn-north-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws-cn:memorydb:cn-north-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "disabled_key"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:us-east-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "aws_managed_key"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:us-east-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "wrong_spec"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:us-east-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "wrong_usage"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:us-east-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "foreign_key"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  mock_resource "aws_memorydb_cluster" {
    defaults = {
      id               = "shop-prod-orders"
      arn              = "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders"
      engine_version   = "7.3"
      cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com", port = 6379 }]
    }
  }

  mock_resource "aws_memorydb_user" {
    defaults = { arn = "arn:aws:memorydb:us-east-1:111122223333:user/mocked" }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = { multi_region_cluster_name = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "main"

  assert {
    condition     = aws_memorydb_cluster.this[0].name == "shop-prod-orders" && aws_memorydb_cluster.this[0].engine == "valkey" && aws_memorydb_cluster.this[0].engine_version == "7.3" && aws_memorydb_cluster.this[0].node_type == "db.r7g.large" && aws_memorydb_cluster.this[0].num_shards == 1 && aws_memorydb_cluster.this[0].num_replicas_per_shard == 0
    error_message = "One Valkey shard with one node, your version and your size."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].tls_enabled && aws_memorydb_cluster.this[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && !aws_memorydb_cluster.this[0].auto_minor_version_upgrade && !aws_memorydb_cluster.this[0].data_tiering
    error_message = "TLS and your key must be on, and AWS must not change the version."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].snapshot_retention_limit == 7 && aws_memorydb_cluster.this[0].final_snapshot_name == "shop-prod-orders-final-${substr(terraform_data.created.id, 0, 8)}" && aws_memorydb_cluster.this[0].snapshot_name == null && aws_memorydb_cluster.this[0].snapshot_arns == null
    error_message = "Seven daily snapshots and a last one, and no restore."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].acl_name == "shop-prod-orders" && aws_memorydb_acl.this.user_names == toset(["shop-prod-orders-app"]) && aws_memorydb_user.this["app"].authentication_mode[0].type == "iam" && aws_memorydb_user.this["app"].access_string == "on ~orders:* resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info"
    error_message = "Only the user with IAM login may log in."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].subnet_group_name == "shop-prod-orders" && length(aws_memorydb_subnet_group.this.subnet_ids) == 2 && aws_memorydb_cluster.this[0].security_group_ids == toset(["sg-0a1b2c3d4e5f60001"]) && aws_memorydb_cluster.this[0].network_type == "ipv4" && aws_memorydb_cluster.this[0].ip_discovery == "ipv4"
    error_message = "Your subnets and your group, with IPv4."
  }

  assert {
    condition     = length(aws_memorydb_parameter_group.this) == 0 && aws_memorydb_cluster.this[0].parameter_group_name == "default.memorydb-valkey7" && aws_memorydb_cluster.this[0].sns_topic_arn == null && aws_memorydb_cluster.this[0].multi_region_cluster_name == null && length(aws_memorydb_cluster.member) == 0 && length(aws_memorydb_multi_region_cluster.this) == 0
    error_message = "No own parameters, no messages and no other Region."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" }) && aws_memorydb_cluster.this[0].description == "MemoryDB cluster shop-prod-orders"
    error_message = "The cluster must have the governance tags and a description."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders" && output.endpoint == "clustercfg.shop-prod-orders.abc123.memorydb.us-east-1.amazonaws.com" && output.port == 6379 && output.user_names == tomap({ app = "shop-prod-orders-app" }) && output.global_id == null && length(output.alarm_arns) == 0
    error_message = "The outputs must name the cluster, its address and its user."
  }

  assert {
    condition = jsondecode(output.connect_policy_json["app"]) == {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ConnectToMemoryDB"
        Effect   = "Allow"
        Action   = "memorydb:Connect"
        Resource = ["arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders", "arn:aws:memorydb:us-east-1:111122223333:user/mocked"]
      }]
    }
    error_message = "The policy must log in to this cluster as this user only."
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0
    error_message = "No alerts by default."
  }
}

run "nulls" {
  command   = apply
  state_key = "nulls"

  variables {
    cluster_name           = null
    tags                   = null
    description            = null
    engine                 = null
    shards                 = null
    replicas               = null
    network_type           = null
    existing_users         = null
    open_access            = null
    parameters             = null
    encryption             = null
    backup_retention_days  = null
    backup_window          = null
    final_snapshot         = null
    restore                = null
    maintenance_window     = null
    global                 = null
    notification_topic_arn = null
    alarms                 = null
    alerts                 = null
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].name == "shop-prod-orders" && aws_memorydb_cluster.this[0].engine == "valkey" && aws_memorydb_cluster.this[0].num_shards == 1 && aws_memorydb_cluster.this[0].num_replicas_per_shard == 0 && aws_memorydb_cluster.this[0].snapshot_retention_limit == 7 && aws_memorydb_cluster.this[0].final_snapshot_name != null && aws_memorydb_cluster.this[0].acl_name == "shop-prod-orders" && aws_memorydb_cluster.this[0].ip_discovery == "ipv4" && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null-fields"

  variables {
    users   = { app = { access_string = "on ~* +@all" } }
    restore = { snapshot_name = "old-orders", s3_arns = null }
    alarms  = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts  = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].snapshot_name == "old-orders" && aws_memorydb_cluster.this[0].snapshot_arns == null && output.user_names["app"] == "shop-prod-orders-app" && length(output.alarm_arns) == 0 && aws_cloudwatch_event_rule.alert["team"].state == "ENABLED" && length(jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern).detail["$or"]) == 3
    error_message = "null fields must use the defaults."
  }
}

run "everything_on" {
  command   = apply
  state_key = "main"

  variables {
    cluster_name           = "shop-prod-orders"
    description            = "Orders"
    tags                   = { Team = "orders", Name = "wrong" }
    node_type              = "db.r6g.xlarge"
    shards                 = 3
    replicas               = 2
    subnet_ids             = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
    security_group_ids     = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60002"]
    backup_retention_days  = 35
    backup_window          = "23:30-00:30"
    maintenance_window     = "sun:23:30-mon:00:30"
    parameters             = { maxmemory-policy = "allkeys-lru", timeout = "300" }
    existing_users         = ["old-batch"]
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:memorydb-messages"
    users = {
      app    = { access_string = "on ~orders:* resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info" }
      report = { access_string = "off ~* +@read" }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", thresholds = { connections = 500, evictions = 10, engine_cpu = 70, cpu = 60 } }
    alerts = {
      team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" }
      all  = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = ["access_changed", "changed", "deleted"], enabled = false }
    }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].arn == run.defaults.arn && aws_memorydb_cluster.this[0].node_type == "db.r6g.xlarge" && aws_memorydb_cluster.this[0].num_shards == 3 && aws_memorydb_cluster.this[0].num_replicas_per_shard == 2 && aws_memorydb_cluster.this[0].snapshot_retention_limit == 35 && aws_memorydb_cluster.this[0].snapshot_window == "23:30-00:30" && aws_memorydb_cluster.this[0].maintenance_window == "sun:23:30-mon:00:30" && aws_memorydb_cluster.this[0].description == "Orders"
    error_message = "Size, shards, replicas and windows must change in place."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].parameter_group_name == "shop-prod-orders-valkey7" && aws_memorydb_parameter_group.this[0].family == "memorydb_valkey7" && { for parameter in aws_memorydb_parameter_group.this[0].parameter : parameter.name => parameter.value } == { maxmemory-policy = "allkeys-lru", timeout = "300" }
    error_message = "The cluster must use its own parameters."
  }

  assert {
    condition     = aws_memorydb_acl.this.user_names == toset(["shop-prod-orders-app", "shop-prod-orders-report", "old-batch"]) && toset(keys(output.connect_policy_json)) == toset(["app", "report"]) && aws_memorydb_cluster.this[0].sns_topic_arn == "arn:aws:sns:us-east-1:111122223333:memorydb-messages"
    error_message = "All users must be in the access list, and the topic must reach the cluster."
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].tags["Team"] == "orders" && aws_memorydb_cluster.this[0].tags["Name"] == "shop-prod-orders" && length(aws_memorydb_cluster.this[0].security_group_ids) == 2 && length(aws_memorydb_subnet_group.this.subnet_ids) == 3
    error_message = "Governance tags must win, and all subnets and groups must arrive."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["connections", "cpu", "denied_commands", "denied_keys", "engine_cpu", "evictions", "free_memory", "login_failures", "memory", "replica_lag", "write_throughput"])
    error_message = "Every alarm must exist, except the one for other Regions."
  }

  assert {
    condition = { for key, alarm in local.alarms : key => [alarm.metric_queries.worst_node.expression, alarm.comparison_operator, alarm.threshold, alarm.evaluation_periods, alarm.treat_missing_data] } == {
      connections      = ["SELECT MAX(CurrConnections) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 500, 3, "notBreaching"]
      cpu              = ["SELECT MAX(CPUUtilization) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 60, 3, "missing"]
      denied_commands  = ["SELECT MAX(CommandAuthorizationFailures) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 0, 1, "notBreaching"]
      denied_keys      = ["SELECT MAX(KeyAuthorizationFailures) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 0, 1, "notBreaching"]
      engine_cpu       = ["SELECT MAX(EngineCPUUtilization) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 70, 3, "missing"]
      evictions        = ["SELECT MAX(Evictions) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 10, 3, "notBreaching"]
      free_memory      = ["SELECT MIN(FreeableMemory) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "LessThanThreshold", 100000000, 3, "notBreaching"]
      login_failures   = ["SELECT MAX(AuthenticationFailures) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 0, 1, "notBreaching"]
      memory           = ["SELECT MAX(DatabaseCapacityUsagePercentage) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 80, 3, "missing"]
      replica_lag      = ["SELECT MAX(ReplicationLag) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 30, 3, "notBreaching"]
      write_throughput = ["SELECT MAX(MaxReplicationThroughput) FROM \"AWS/MemoryDB\" WHERE ClusterName = 'shop-prod-orders'", "GreaterThanThreshold", 100000000, 3, "notBreaching"]
    }
    error_message = "Each alarm must watch the worst node of this cluster with the right numbers."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == {
      source        = ["aws.memorydb"]
      "detail-type" = ["AWS API Call via CloudTrail"]
      detail = {
        eventSource = ["memorydb.amazonaws.com"]
        errorCode   = [{ exists = false }]
        "$or" = [
          { eventName = ["DeleteACL", "UpdateACL"], requestParameters = { aCLName = ["shop-prod-orders"] } },
          { eventName = ["DeleteUser", "UpdateUser"], requestParameters = { userName = ["old-batch", "shop-prod-orders-app", "shop-prod-orders-report"] } },
          { eventName = ["DeleteCluster"], requestParameters = { clusterName = ["shop-prod-orders"] } },
        ]
      }
    }
    error_message = "An alert must name only this cluster, its access list and its users."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["team"].name == "shop-prod-orders-memorydb-team" && aws_cloudwatch_event_target.alert["team"].arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" && jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern).detail["$or"][2] == { eventName = ["UpdateCluster"], requestParameters = { clusterName = ["shop-prod-orders"] } }
    error_message = "enabled = false must pause a rule, and changed must watch UpdateCluster."
  }
}

run "everything_off" {
  command   = apply
  state_key = "main"

  assert {
    condition     = aws_memorydb_cluster.this[0].arn == run.defaults.arn && aws_memorydb_cluster.this[0].parameter_group_name == "default.memorydb-valkey7" && length(aws_memorydb_parameter_group.this) == 0 && aws_memorydb_cluster.this[0].sns_topic_arn == null && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && aws_memorydb_cluster.this[0].num_shards == 1 && aws_memorydb_acl.this.user_names == toset(["shop-prod-orders-app"])
    error_message = "Everything extra must go, and the cluster must stay."
  }
}

run "refused_new_name" {
  command   = plan
  state_key = "main"

  variables {
    name = "basket"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "refused_new_cluster_name" {
  command   = plan
  state_key = "main"

  variables {
    cluster_name = "shop-prod-basket"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "refused_other_key" {
  command   = plan
  state_key = "main"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "refused_aws_key" {
  command   = plan
  state_key = "main"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "refused_data_tiering" {
  command   = plan
  state_key = "main"

  variables {
    node_type = "db.r6gd.xlarge"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "refused_network_type" {
  command   = plan
  state_key = "main"

  variables {
    network_type = "dual_stack"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "refused_global" {
  command   = plan
  state_key = "main"

  variables {
    global    = { create = true }
    node_type = "db.r7g.xlarge"
  }

  expect_failures = [terraform_data.created]
}

run "refused_join" {
  command   = plan
  state_key = "main"

  variables {
    global    = { id = "ldgnf-shop-prod-orders" }
    node_type = "db.r7g.xlarge"
  }

  expect_failures = [terraform_data.created]
}

run "refused_search" {
  command   = plan
  state_key = "main"

  variables {
    parameters = { search-enabled = "yes" }
  }

  expect_failures = [terraform_data.created]
}

run "refused_other_region" {
  command   = plan
  state_key = "main"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [terraform_data.created]
}

run "nothing_is_lost_after_refused_changes" {
  command   = plan
  state_key = "main"

  assert {
    condition     = aws_memorydb_cluster.this[0].arn == run.defaults.arn && aws_memorydb_cluster.this[0].id == run.defaults.id
    error_message = "The next good plan must keep the cluster."
  }
}

run "restore_later_is_ignored" {
  command   = apply
  state_key = "main"

  variables {
    restore = { snapshot_name = "old-orders" }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].arn == run.defaults.arn && aws_memorydb_cluster.this[0].snapshot_name == null
    error_message = "A later restore must not make a new cluster."
  }
}

run "users_change" {
  command   = apply
  state_key = "main"

  variables {
    users = { web = { access_string = "on ~* +@read" } }
  }

  assert {
    condition     = aws_memorydb_acl.this.user_names == toset(["shop-prod-orders-web"]) && keys(aws_memorydb_user.this) == ["web"]
    error_message = "A user can go and another one can come."
  }
}

run "open_access" {
  command   = apply
  state_key = "main"

  variables {
    users       = {}
    open_access = true
    alerts      = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].acl_name == "open-access" && length(aws_memorydb_user.this) == 0 && length(aws_memorydb_acl.this.user_names) == 0 && aws_memorydb_cluster.this[0].tls_enabled && length(output.connect_policy_json) == 0 && aws_memorydb_cluster.this[0].arn == run.defaults.arn
    error_message = "Only open_access may use the open list of AWS, and TLS stays."
  }

  assert {
    condition     = length(jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern).detail["$or"]) == 2
    error_message = "Without users an alert has no pattern for users."
  }
}

run "open_access_off" {
  command   = apply
  state_key = "main"

  assert {
    condition     = aws_memorydb_cluster.this[0].acl_name == "shop-prod-orders" && length(aws_memorydb_user.this) == 1
    error_message = "Going back must close the access again."
  }
}

run "redis" {
  command   = apply
  state_key = "redis"

  variables {
    engine         = "redis"
    engine_version = "7.0"
    parameters     = { timeout = "300" }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].engine == "redis" && aws_memorydb_cluster.this[0].engine_version == "7.0" && aws_memorydb_cluster.this[0].parameter_group_name == "shop-prod-orders-redis7" && aws_memorydb_parameter_group.this[0].family == "memorydb_redis7"
    error_message = "Redis OSS must have its own parameters."
  }
}

run "redis_to_valkey" {
  command   = apply
  state_key = "redis"

  variables {
    engine_version = "7.2"
    parameters     = { timeout = "300" }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].arn == run.redis.arn && aws_memorydb_cluster.this[0].engine == "valkey" && aws_memorydb_cluster.this[0].engine_version == "7.2" && aws_memorydb_cluster.this[0].parameter_group_name == "shop-prod-orders-valkey7" && aws_memorydb_parameter_group.this[0].family == "memorydb_valkey7"
    error_message = "The engine must change in place, with new parameters."
  }
}

run "redis_default_parameters" {
  command   = apply
  state_key = "redis-default-parameters"

  variables {
    engine         = "redis"
    engine_version = "7.1"
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].parameter_group_name == "default.memorydb-redis7"
    error_message = "Redis OSS must use its default parameters."
  }
}

run "vector_search" {
  command   = apply
  state_key = "search"

  variables {
    parameters = { search-enabled = "yes" }
  }

  assert {
    condition     = aws_memorydb_parameter_group.this[0].parameter == toset([{ name = "search-enabled", value = "yes" }]) && terraform_data.created.output.search
    error_message = "Vector search must reach a new cluster."
  }
}

run "refused_search_off" {
  command   = plan
  state_key = "search"

  variables {
    parameters = {}
  }

  expect_failures = [terraform_data.created]
}

run "data_tiering" {
  command   = apply
  state_key = "tiering"

  variables {
    node_type  = "db.r6gd.8xlarge"
    parameters = { maxmemory-policy = "volatile-lru" }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].data_tiering
    error_message = "db.r6gd nodes must have data tiering."
  }
}

run "refused_tiering_off" {
  command   = plan
  state_key = "tiering"

  variables {
    node_type = "db.r6g.xlarge"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "aws_key" {
  command   = apply
  state_key = "aws-key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].kms_key_arn == null && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must use the key of the service."
  }
}

run "refused_own_key_later" {
  command   = plan
  state_key = "aws-key"

  expect_failures = [aws_memorydb_cluster.this]
}

run "smallest" {
  command   = apply
  state_key = "smallest"

  variables {
    node_type             = "db.t4g.small"
    replicas              = 0
    subnet_ids            = ["subnet-0a1b2c3d"]
    backup_retention_days = 0
    final_snapshot        = false
    backup_window         = "01:00-02:00"
    alarms                = { create = true, disabled = ["memory", "engine_cpu"], thresholds = { memory = 50 } }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].num_replicas_per_shard == 0 && aws_memorydb_cluster.this[0].snapshot_retention_limit == 0 && aws_memorydb_cluster.this[0].final_snapshot_name == null
    error_message = "One node without snapshots must work."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["cpu", "denied_commands", "denied_keys", "free_memory", "login_failures", "write_throughput"]) && local.alarms.cpu.threshold == 45
    error_message = "disabled must win over thresholds, a small node has a CPU alarm, and there is no lag without replicas."
  }
}

run "largest" {
  command   = apply
  state_key = "largest"

  variables {
    node_type  = "db.r6g.16xlarge"
    shards     = 100
    replicas   = 4
    subnet_ids = [for number in range(10, 30) : "subnet-0a1b2c3d4e5f600${number}"]
    alarms     = { create = true }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].num_shards == 100 && aws_memorydb_cluster.this[0].num_replicas_per_shard == 4 && length(aws_memorydb_subnet_group.this.subnet_ids) == 20 && !contains(keys(output.alarm_arns), "cpu")
    error_message = "500 nodes and 20 subnets are the most, and large nodes have no CPU alarm by default."
  }
}

run "one_subnet" {
  command   = plan
  state_key = "one-subnet"

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
    alarms     = { create = true }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].num_replicas_per_shard == 0 && !contains(keys(local.alarms), "replica_lag") && contains(keys(local.alarms), "memory")
    error_message = "By default there is no replica, one subnet is enough and there is no alarm for the lag."
  }
}

run "one_replica" {
  command   = plan
  state_key = "one-replica"

  variables {
    replicas = 1
    alarms   = { create = true }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].num_replicas_per_shard == 1 && local.alarms["replica_lag"].threshold == 30
    error_message = "One replica turns on high availability, with an alarm for its lag."
  }
}

run "five_replicas" {
  command   = apply
  state_key = "five-replicas"

  variables {
    replicas = 5
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].num_replicas_per_shard == 5
    error_message = "Five replicas must work."
  }
}

run "names" {
  command   = apply
  state_key = "names"

  variables {
    name           = "orders-and-customers-of-all-shops-in-europe"
    cluster_name   = "a234567890123456789012345678901234567890"
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"
    users          = {}
    existing_users = ["b234567890123456789012345678901234567890"]
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].name == "a234567890123456789012345678901234567890" && aws_memorydb_acl.this.name == aws_memorydb_cluster.this[0].name && aws_memorydb_subnet_group.this.name == aws_memorydb_cluster.this[0].name && aws_memorydb_cluster.this[0].tags["Name"] == aws_memorydb_cluster.this[0].name
    error_message = "Names with 40 characters must reach all resources."
  }
}

run "longest_user_name" {
  command   = apply
  state_key = "longest-user-name"

  variables {
    cluster_name = "a23456789012345678901234567890123456"
  }

  assert {
    condition     = output.user_names["app"] == "a23456789012345678901234567890123456-app"
    error_message = "A login name with 40 characters must work."
  }
}

run "ipv6" {
  command   = apply
  state_key = "ipv6"

  variables {
    network_type = "ipv6"
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].network_type == "ipv6" && aws_memorydb_cluster.this[0].ip_discovery == "ipv6"
    error_message = "IPv6 subnets need IPv6 discovery."
  }
}

run "dual_stack" {
  command   = apply
  state_key = "dual-stack"

  variables {
    network_type = "dual_stack"
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].network_type == "dual_stack" && aws_memorydb_cluster.this[0].ip_discovery == "ipv4"
    error_message = "dual_stack must tell the clients the IPv4 addresses."
  }
}

run "restore_from_s3" {
  command   = apply
  state_key = "s3"

  variables {
    restore = { s3_arns = ["arn:aws:s3:::shop-backups/2026/orders-0001.rdb", "arn:aws:s3:::shop-backups/2026/orders-0002.rdb"] }
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].snapshot_arns == tolist(["arn:aws:s3:::shop-backups/2026/orders-0001.rdb", "arn:aws:s3:::shop-backups/2026/orders-0002.rdb"]) && aws_memorydb_cluster.this[0].snapshot_name == null
    error_message = "The files must reach the new cluster."
  }
}

run "restore_removed" {
  command   = apply
  state_key = "s3"

  assert {
    condition     = aws_memorydb_cluster.this[0].arn == run.restore_from_s3.arn && length(aws_memorydb_cluster.this[0].snapshot_arns) == 2
    error_message = "Removing restore later must not change the cluster."
  }
}

run "only_existing_users" {
  command   = apply
  state_key = "only-existing-users"

  variables {
    users          = {}
    existing_users = ["old-batch"]
  }

  assert {
    condition     = aws_memorydb_acl.this.user_names == toset(["old-batch"]) && length(aws_memorydb_user.this) == 0 && length(output.connect_policy_json) == 0
    error_message = "Users made by hand must be enough."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  providers = {
    aws = aws.china
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = output.arn == "arn:aws-cn:memorydb:cn-north-1:111122223333:cluster/shop-prod-orders" && jsondecode(output.connect_policy_json["app"]).Statement[0].Resource[0] == output.arn
    error_message = "The module must work in the China partition."
  }
}

run "first_region" {
  command   = apply
  state_key = "first"

  variables {
    node_type              = "db.r7g.xlarge"
    global                 = { create = true }
    shards                 = 2
    alarms                 = { create = true }
    restore                = { snapshot_name = "old-orders" }
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this[0].multi_region_cluster_name_suffix == "shop-prod-orders" && aws_memorydb_multi_region_cluster.this[0].engine == "valkey" && aws_memorydb_multi_region_cluster.this[0].engine_version == "7.3" && aws_memorydb_multi_region_cluster.this[0].node_type == "db.r7g.xlarge" && aws_memorydb_multi_region_cluster.this[0].num_shards == 2 && aws_memorydb_multi_region_cluster.this[0].tls_enabled && aws_memorydb_multi_region_cluster.this[0].tags["Application"] == "shop"
    error_message = "The first call must make the multi-Region cluster with its settings."
  }

  assert {
    condition     = length(aws_memorydb_cluster.this) == 0 && aws_memorydb_cluster.member[0].multi_region_cluster_name == "ldgnf-shop-prod-orders" && aws_memorydb_cluster.member[0].name == "shop-prod-orders" && aws_memorydb_cluster.member[0].num_shards == 2 && aws_memorydb_cluster.member[0].node_type == "db.r7g.xlarge" && aws_memorydb_cluster.member[0].engine_version == "7.3" && aws_memorydb_cluster.member[0].tls_enabled && aws_memorydb_cluster.member[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_memorydb_cluster.member[0].acl_name == "shop-prod-orders" && aws_memorydb_cluster.member[0].snapshot_retention_limit == 7 && aws_memorydb_cluster.member[0].final_snapshot_name != null && aws_memorydb_cluster.member[0].snapshot_name == "old-orders" && aws_memorydb_cluster.member[0].sns_topic_arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" && !aws_memorydb_cluster.member[0].auto_minor_version_upgrade
    error_message = "The first Region must join with its own key, users and snapshots."
  }

  assert {
    condition     = output.global_id == "ldgnf-shop-prod-orders" && output.arn == "arn:aws:memorydb:us-east-1:111122223333:cluster/shop-prod-orders" && output.port == 6379 && contains(keys(output.alarm_arns), "global_lag") && local.alarms.global_lag.threshold == 60000 && local.alarms.global_lag.metric_queries.worst_node.expression == "SELECT MAX(MultiRegionClusterReplicationLag) FROM \"AWS/MemoryDB\""
    error_message = "The outputs must have the ID for the next Region, and the lag has an alarm."
  }
}

run "first_region_changes" {
  command   = apply
  state_key = "first"

  variables {
    node_type             = "db.r7g.xlarge"
    global                = { create = true }
    shards                = 3
    replicas              = 2
    engine_version        = "7.4"
    backup_retention_days = 1
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this[0].num_shards == 3 && aws_memorydb_multi_region_cluster.this[0].engine_version == "7.4" && aws_memorydb_cluster.member[0].num_shards == 2 && aws_memorydb_cluster.member[0].engine_version == "7.3" && aws_memorydb_cluster.member[0].num_replicas_per_shard == 2 && aws_memorydb_cluster.member[0].snapshot_retention_limit == 1 && aws_memorydb_cluster.member[0].arn == run.first_region.arn
    error_message = "Shards and version must change only through the multi-Region cluster, replicas and snapshots in the Region."
  }
}

run "refused_global_node_type" {
  command   = plan
  state_key = "first"

  variables {
    node_type = "db.r7g.2xlarge"
    global    = { create = true }
    shards    = 3
  }

  expect_failures = [aws_memorydb_multi_region_cluster.this]
}

run "refused_global_removed" {
  command   = plan
  state_key = "first"

  variables {
    node_type = "db.r7g.xlarge"
  }

  expect_failures = [terraform_data.created]
}

run "refused_first_becomes_joined" {
  command   = plan
  state_key = "first"

  variables {
    node_type = "db.r7g.xlarge"
    global    = { id = "ldgnf-shop-prod-orders" }
  }

  expect_failures = [terraform_data.created]
}

run "refused_global_name" {
  command   = plan
  state_key = "first"

  variables {
    node_type    = "db.r7g.xlarge"
    cluster_name = "shop-prod-basket"
    global       = { create = true }
    shards       = 3
  }

  expect_failures = [aws_memorydb_multi_region_cluster.this]
}

run "first_region_after_refused_changes" {
  command   = plan
  state_key = "first"

  variables {
    node_type      = "db.r7g.xlarge"
    global         = { create = true }
    shards         = 3
    engine_version = "7.4"
  }

  assert {
    condition     = aws_memorydb_cluster.member[0].arn == run.first_region.arn && aws_memorydb_multi_region_cluster.this[0].num_shards == 3
    error_message = "The next good plan must keep both clusters."
  }
}

run "second_region" {
  command   = apply
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type   = "db.r7g.xlarge"
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global      = { id = "ldgnf-shop-prod-orders" }
    shards      = 2
    replicas    = 0
  }

  assert {
    condition     = length(aws_memorydb_multi_region_cluster.this) == 0 && aws_memorydb_cluster.member[0].multi_region_cluster_name == "ldgnf-shop-prod-orders" && aws_memorydb_cluster.member[0].num_shards == 2 && aws_memorydb_cluster.member[0].num_replicas_per_shard == 0 && aws_memorydb_cluster.member[0].kms_key_arn == "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" && output.global_id == "ldgnf-shop-prod-orders" && output.arn == "arn:aws:memorydb:eu-central-1:111122223333:cluster/shop-prod-orders"
    error_message = "A second Region must only join, with its own key and replicas."
  }
}

run "second_region_other_shards" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type   = "db.r7g.xlarge"
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global      = { id = "ldgnf-shop-prod-orders" }
    shards      = 3
  }

  expect_failures = [check.joined_shards]
}

run "refused_second_region_other_id" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type   = "db.r7g.xlarge"
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global      = { id = "ldgnf-shop-prod-basket" }
    shards      = 2
  }

  expect_failures = [aws_memorydb_cluster.member]
}

run "refused_second_region_other_size" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type   = "db.r7g.2xlarge"
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global      = { id = "ldgnf-shop-prod-orders" }
    shards      = 2
  }

  expect_failures = [aws_memorydb_cluster.member]
}

run "refused_second_region_other_name" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    cluster_name = "shop-prod-basket"
    node_type    = "db.r7g.xlarge"
    kms_key_arn  = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global       = { id = "ldgnf-shop-prod-orders" }
    shards       = 2
  }

  expect_failures = [aws_memorydb_cluster.member]
}

run "refused_second_region_other_key" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type   = "db.r7g.xlarge"
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/mrk-11111111111141118111111111111111"
    global      = { id = "ldgnf-shop-prod-orders" }
    shards      = 2
  }

  expect_failures = [aws_memorydb_cluster.member]
}

run "refused_second_region_other_network" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type    = "db.r7g.xlarge"
    kms_key_arn  = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global       = { id = "ldgnf-shop-prod-orders" }
    shards       = 2
    network_type = "ipv6"
  }

  expect_failures = [aws_memorydb_cluster.member]
}

run "second_region_stays" {
  command   = apply
  state_key = "second"

  providers = {
    aws = aws.frankfurt
  }

  variables {
    node_type   = "db.r7g.xlarge"
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    global      = { id = "ldgnf-shop-prod-orders" }
    shards      = 2
    replicas    = 1
  }

  assert {
    condition     = aws_memorydb_cluster.member[0].arn == run.second_region.arn && aws_memorydb_cluster.member[0].num_replicas_per_shard == 1
    error_message = "A joined Region can change its replicas."
  }
}

run "first_apply_failed" {
  command   = apply
  state_key = "failed"

  plan_options {
    target = [terraform_data.created, aws_memorydb_subnet_group.this, aws_memorydb_acl.this]
  }

  assert {
    condition     = aws_memorydb_acl.this.name == "shop-prod-orders" && aws_memorydb_subnet_group.this.name == "shop-prod-orders"
    error_message = "This state has everything but the cluster."
  }
}

run "global_after_a_failed_first_apply" {
  command   = plan
  state_key = "failed"

  variables {
    node_type = "db.r7g.xlarge"
    global    = { create = true }
  }

  expect_failures = [terraform_data.created]
}

run "global_after_a_failed_first_apply_with_replace" {
  command   = apply
  state_key = "failed"

  plan_options {
    replace = [terraform_data.created]
  }

  variables {
    node_type = "db.r7g.xlarge"
    global    = { create = true }
  }

  assert {
    condition     = terraform_data.created.output.kind == "first" && length(aws_memorydb_cluster.member) == 1
    error_message = "With -replace a corrected global must work."
  }
}

run "first_apply_failed_again" {
  command   = apply
  state_key = "failed-name"

  plan_options {
    target = [terraform_data.created, aws_memorydb_subnet_group.this, aws_memorydb_acl.this]
  }

  assert {
    condition     = aws_memorydb_acl.this.name == "shop-prod-orders"
    error_message = "This state has everything but the cluster."
  }
}

run "other_name_after_a_failed_first_apply" {
  command   = apply
  state_key = "failed-name"

  variables {
    cluster_name = "shop-prod-basket"
  }

  assert {
    condition     = aws_memorydb_cluster.this[0].name == "shop-prod-basket" && aws_memorydb_acl.this.name == "shop-prod-basket" && aws_memorydb_acl.this.user_names == toset(["shop-prod-basket-app"]) && aws_memorydb_subnet_group.this.name == "shop-prod-basket"
    error_message = "While there is no cluster, a name must be free to change, with all that has the same name."
  }
}

run "wrong_application" {
  command   = plan
  state_key = "wrong-application"

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_first_character" {
  command   = plan
  state_key = "wrong-application-first-character"

  variables {
    application = "1shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command   = plan
  state_key = "wrong-environment"

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command   = plan
  state_key = "wrong-name"

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "wrong_name_too_long" {
  command   = plan
  state_key = "wrong-name-too-long"

  variables {
    name         = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    cluster_name = "orders"
  }

  expect_failures = [var.name]
}

run "wrong_cluster_name_too_long" {
  command   = plan
  state_key = "wrong-cluster-name-too-long"

  variables {
    cluster_name   = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    users          = {}
    existing_users = ["old-batch"]
  }

  expect_failures = [var.cluster_name]
}

run "wrong_default_name_too_long" {
  command   = plan
  state_key = "wrong-default-name-too-long"

  variables {
    name           = "orders-and-customers-of-all-shops"
    users          = {}
    existing_users = ["old-batch"]
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_double_hyphen" {
  command   = plan
  state_key = "wrong-cluster-name-double-hyphen"

  variables {
    cluster_name   = "shop--orders"
    users          = {}
    existing_users = ["old-batch"]
  }

  expect_failures = [var.cluster_name]
}

run "wrong_tags_too_many" {
  command   = plan
  state_key = "wrong-tags-too-many"

  variables {
    tags = { for number in range(47) : "key${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_reserved" {
  command   = plan
  state_key = "wrong-tags-reserved"

  variables {
    tags = { "AWS:team" = "orders" }
  }

  expect_failures = [var.tags]
}

run "wrong_description_empty" {
  command   = plan
  state_key = "wrong-description-empty"

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "wrong_description_too_long" {
  command   = plan
  state_key = "wrong-description-too-long"

  variables {
    description = join("", [for number in range(256) : "a"])
  }

  expect_failures = [var.description]
}

run "wrong_engine" {
  command   = plan
  state_key = "wrong-engine"

  variables {
    engine = "memcached"
  }

  expect_failures = [var.engine]
}

run "wrong_valkey_version" {
  command   = plan
  state_key = "wrong-valkey-version"

  variables {
    engine_version = "7.1"
  }

  expect_failures = [var.engine_version]
}

run "wrong_valkey_patch_version" {
  command   = plan
  state_key = "wrong-valkey-patch-version"

  variables {
    engine_version = "7.2.6"
  }

  expect_failures = [var.engine_version]
}

run "wrong_redis_version" {
  command   = plan
  state_key = "wrong-redis-version"

  variables {
    engine         = "redis"
    engine_version = "6.2"
  }

  expect_failures = [var.engine_version]
}

run "wrong_node_type" {
  command   = plan
  state_key = "wrong-node-type"

  variables {
    node_type = "db.r5.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_type_tiering_size" {
  command   = plan
  state_key = "wrong-node-type-tiering-size"

  variables {
    node_type = "db.r6gd.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_shards_zero" {
  command   = plan
  state_key = "wrong-shards-zero"

  variables {
    shards = 0
  }

  expect_failures = [var.shards]
}

run "wrong_shards_fraction" {
  command   = plan
  state_key = "wrong-shards-fraction"

  variables {
    shards = 1.5
  }

  expect_failures = [var.shards]
}

run "wrong_too_many_nodes" {
  command   = plan
  state_key = "wrong-too-many-nodes"

  variables {
    shards   = 251
    replicas = 1
  }

  expect_failures = [var.shards]
}

run "wrong_replicas_too_many" {
  command   = plan
  state_key = "wrong-replicas-too-many"

  variables {
    replicas = 6
  }

  expect_failures = [var.replicas]
}

run "wrong_replicas_negative" {
  command   = plan
  state_key = "wrong-replicas-negative"

  variables {
    replicas = -1
  }

  expect_failures = [var.replicas]
}

run "wrong_replicas_fraction" {
  command   = plan
  state_key = "wrong-replicas-fraction"

  variables {
    replicas = 0.5
  }

  expect_failures = [var.replicas]
}

run "wrong_subnet_id" {
  command   = plan
  state_key = "wrong-subnet-id"

  variables {
    subnet_ids = ["subnet-1", "subnet-0a1b2c3d4e5f60002"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_missing" {
  command   = plan
  state_key = "wrong-subnets-missing"

  variables {
    subnet_ids = []
    replicas   = 0
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_twice" {
  command   = plan
  state_key = "wrong-subnets-twice"

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_too_many" {
  command   = plan
  state_key = "wrong-subnets-too-many"

  variables {
    subnet_ids = [for number in range(10, 31) : "subnet-0a1b2c3d4e5f600${number}"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_one_subnet_with_replica" {
  command   = plan
  state_key = "wrong-one-subnet-with-replica"

  variables {
    replicas   = 1
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_security_groups_missing" {
  command   = plan
  state_key = "wrong-security-groups-missing"

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_security_group" {
  command   = plan
  state_key = "wrong-security-group"

  variables {
    security_group_ids = ["default"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_security_groups_twice" {
  command   = plan
  state_key = "wrong-security-groups-twice"

  variables {
    security_group_ids = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_network_type" {
  command   = plan
  state_key = "wrong-network-type"

  variables {
    network_type = "dualstack"
  }

  expect_failures = [var.network_type]
}

run "wrong_no_users" {
  command   = plan
  state_key = "wrong-no-users"

  variables {
    users = {}
  }

  expect_failures = [var.users]
}

run "wrong_users_with_open_access" {
  command   = plan
  state_key = "wrong-users-with-open-access"

  variables {
    open_access = true
  }

  expect_failures = [var.users]
}

run "wrong_existing_users_with_open_access" {
  command   = plan
  state_key = "wrong-existing-users-with-open-access"

  variables {
    users          = {}
    existing_users = ["old-batch"]
    open_access    = true
  }

  expect_failures = [var.users]
}

run "wrong_users_too_many" {
  command   = plan
  state_key = "wrong-users-too-many"

  variables {
    existing_users = [for number in range(100) : "user${number}"]
  }

  expect_failures = [var.users]
}

run "wrong_user_label" {
  command   = plan
  state_key = "wrong-user-label"

  variables {
    users = { App = { access_string = "on ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_name_too_long" {
  command   = plan
  state_key = "wrong-user-name-too-long"

  variables {
    users = { application-of-the-whole-shop = { access_string = "on ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_null" {
  command   = plan
  state_key = "wrong-user-null"

  variables {
    users = { app = null }
  }

  expect_failures = [var.users]
}

run "wrong_access_string_without_on" {
  command   = plan
  state_key = "wrong-access-string-without-on"

  variables {
    users = { app = { access_string = "~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_access_string_null" {
  command   = plan
  state_key = "wrong-access-string-null"

  variables {
    users = { app = { access_string = null } }
  }

  expect_failures = [var.users]
}

run "wrong_access_string_with_password" {
  command   = plan
  state_key = "wrong-access-string-with-password"

  variables {
    users = { app = { access_string = "on >example ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_access_string_nopass" {
  command   = plan
  state_key = "wrong-access-string-nopass"

  variables {
    users = { app = { access_string = "on nopass ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_access_string_reset" {
  command   = plan
  state_key = "wrong-access-string-reset"

  variables {
    users = { app = { access_string = "on ~* reset" } }
  }

  expect_failures = [var.users]
}

run "wrong_access_string_spaces" {
  command   = plan
  state_key = "wrong-access-string-spaces"

  variables {
    users = { app = { access_string = "on  ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_twice" {
  command   = plan
  state_key = "wrong-user-twice"

  variables {
    existing_users = ["shop-prod-orders-app"]
  }

  expect_failures = [var.users]
}

run "wrong_existing_user" {
  command   = plan
  state_key = "wrong-existing-user"

  variables {
    existing_users = ["Old"]
  }

  expect_failures = [var.existing_users]
}

run "wrong_existing_user_default" {
  command   = plan
  state_key = "wrong-existing-user-default"

  variables {
    existing_users = ["default"]
  }

  expect_failures = [var.existing_users]
}

run "wrong_parameter_name" {
  command   = plan
  state_key = "wrong-parameter-name"

  variables {
    parameters = { Timeout = "300" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_empty" {
  command   = plan
  state_key = "wrong-parameter-empty"

  variables {
    parameters = { notify-keyspace-events = "" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_null" {
  command   = plan
  state_key = "wrong-parameter-null"

  variables {
    parameters = { timeout = null }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameters_with_global" {
  command   = plan
  state_key = "wrong-parameters-with-global"

  variables {
    parameters = { timeout = "300" }
    global     = { create = true }
    node_type  = "db.r7g.xlarge"
  }

  expect_failures = [var.parameters]
}

run "wrong_search_value" {
  command   = plan
  state_key = "wrong-search-value"

  variables {
    parameters = { search-enabled = "on" }
  }

  expect_failures = [var.parameters]
}

run "wrong_search_with_shards" {
  command   = plan
  state_key = "wrong-search-with-shards"

  variables {
    parameters = { search-enabled = "yes" }
    shards     = 2
  }

  expect_failures = [var.parameters]
}

run "wrong_search_with_tiering" {
  command   = plan
  state_key = "wrong-search-with-tiering"

  variables {
    parameters = { search-enabled = "yes" }
    node_type  = "db.r6gd.xlarge"
  }

  expect_failures = [var.parameters]
}

run "wrong_search_with_old_version" {
  command   = plan
  state_key = "wrong-search-with-old-version"

  variables {
    parameters     = { search-enabled = "yes" }
    engine         = "redis"
    engine_version = "7.0"
  }

  expect_failures = [var.parameters]
}

run "wrong_policy_with_tiering" {
  command   = plan
  state_key = "wrong-policy-with-tiering"

  variables {
    parameters = { maxmemory-policy = "allkeys-lfu" }
    node_type  = "db.r6gd.xlarge"
  }

  expect_failures = [var.parameters]
}

run "wrong_encryption" {
  command   = plan
  state_key = "wrong-encryption"

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "wrong_key_alias" {
  command   = plan
  state_key = "wrong-key-alias"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_id" {
  command   = plan
  state_key = "wrong-key-id"

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing" {
  command   = plan
  state_key = "wrong-key-missing"

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command   = plan
  state_key = "wrong-key-with-aws-key"

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_region" {
  command   = plan
  state_key = "wrong-key-region"

  variables {
    kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "disabled_key" {
  command   = plan
  state_key = "disabled-key"

  providers = {
    aws = aws.disabled_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "aws_managed_key" {
  command   = plan
  state_key = "aws-managed-key"

  providers = {
    aws = aws.aws_managed_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_spec" {
  command   = plan
  state_key = "wrong-spec"

  providers = {
    aws = aws.wrong_spec
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_usage" {
  command   = plan
  state_key = "wrong-usage"

  providers = {
    aws = aws.wrong_usage
  }

  expect_failures = [data.aws_kms_key.this]
}

run "foreign_key" {
  command   = plan
  state_key = "foreign-key"

  providers = {
    aws = aws.foreign_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_retention_too_long" {
  command   = plan
  state_key = "wrong-retention-too-long"

  variables {
    backup_retention_days = 36
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_retention_negative" {
  command   = plan
  state_key = "wrong-retention-negative"

  variables {
    backup_retention_days = -1
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_retention_fraction" {
  command   = plan
  state_key = "wrong-retention-fraction"

  variables {
    backup_retention_days = 1.5
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_backup_window" {
  command   = plan
  state_key = "wrong-backup-window"

  variables {
    backup_window = "1:00-2:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_backup_window_too_short" {
  command   = plan
  state_key = "wrong-backup-window-too-short"

  variables {
    backup_window = "23:30-00:29"
  }

  expect_failures = [var.backup_window]
}

run "wrong_restore_empty" {
  command   = plan
  state_key = "wrong-restore-empty"

  variables {
    restore = {}
  }

  expect_failures = [var.restore]
}

run "wrong_restore_both" {
  command   = plan
  state_key = "wrong-restore-both"

  variables {
    restore = { snapshot_name = "old", s3_arns = ["arn:aws:s3:::shop-backups/orders.rdb"] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_snapshot_arn" {
  command   = plan
  state_key = "wrong-restore-snapshot-arn"

  variables {
    restore = { snapshot_name = "arn:aws:memorydb:us-east-1:111122223333:snapshot/old" }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_files_empty" {
  command   = plan
  state_key = "wrong-restore-files-empty"

  variables {
    restore = { s3_arns = [] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_file_with_comma" {
  command   = plan
  state_key = "wrong-restore-file-with-comma"

  variables {
    restore = { s3_arns = ["arn:aws:s3:::shop-backups/a,b.rdb"] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_in_second_region" {
  command   = plan
  state_key = "wrong-restore-in-second-region"

  variables {
    restore   = { snapshot_name = "old" }
    global    = { id = "ldgnf-shop-prod-orders" }
    node_type = "db.r7g.xlarge"
  }

  expect_failures = [var.restore]
}

run "wrong_maintenance_window" {
  command   = plan
  state_key = "wrong-maintenance-window"

  variables {
    maintenance_window = "sunday"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_maintenance_window_too_short" {
  command   = plan
  state_key = "wrong-maintenance-window-too-short"

  variables {
    maintenance_window = "sun:03:00-sun:03:59"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_global_empty" {
  command   = plan
  state_key = "wrong-global-empty"

  variables {
    node_type = "db.r7g.xlarge"
    global    = {}
  }

  expect_failures = [var.global]
}

run "wrong_global_both" {
  command   = plan
  state_key = "wrong-global-both"

  variables {
    node_type = "db.r7g.xlarge"
    global    = { create = true, id = "ldgnf-shop-prod-orders" }
  }

  expect_failures = [var.global]
}

run "wrong_global_id" {
  command   = plan
  state_key = "wrong-global-id"

  variables {
    node_type = "db.r7g.xlarge"
    global    = { id = "shop" }
  }

  expect_failures = [var.global]
}

run "wrong_global_small_node" {
  command   = plan
  state_key = "wrong-global-small-node"

  variables {
    global = { create = true }
  }

  expect_failures = [var.global]
}

run "wrong_global_old_node" {
  command   = plan
  state_key = "wrong-global-old-node"

  variables {
    global    = { create = true }
    node_type = "db.r6g.xlarge"
  }

  expect_failures = [var.global]
}

run "wrong_global_old_version" {
  command   = plan
  state_key = "wrong-global-old-version"

  variables {
    node_type      = "db.r7g.xlarge"
    global         = { create = true }
    engine_version = "7.2"
  }

  expect_failures = [var.global]
}

run "wrong_global_redis" {
  command   = plan
  state_key = "wrong-global-redis"

  variables {
    node_type      = "db.r7g.xlarge"
    global         = { create = true }
    engine         = "redis"
    engine_version = "7.1"
  }

  expect_failures = [var.global]
}

run "wrong_notification_topic" {
  command   = plan
  state_key = "wrong-notification-topic"

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:messages.fifo"
  }

  expect_failures = [var.notification_topic_arn]
}

run "wrong_notification_topic_region" {
  command   = plan
  state_key = "wrong-notification-topic-region"

  variables {
    notification_topic_arn = "arn:aws:sns:eu-central-1:111122223333:messages"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "wrong_notification_topic_account" {
  command   = plan
  state_key = "wrong-notification-topic-account"

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:444455556666:messages"
  }

  expect_failures = [aws_memorydb_cluster.this]
}

run "wrong_notification_topic_account_global" {
  command   = plan
  state_key = "wrong-notification-topic-account-global"

  variables {
    node_type              = "db.r7g.xlarge"
    global                 = { create = true }
    shards                 = 2
    notification_topic_arn = "arn:aws:sns:us-east-1:444455556666:messages"
  }

  expect_failures = [aws_memorydb_cluster.member]
}

run "wrong_alarm_topic" {
  command   = plan
  state_key = "wrong-alarm-topic"

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key" {
  command   = plan
  state_key = "wrong-alarm-key"

  variables {
    alarms = { disabled = ["swap"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command   = plan
  state_key = "wrong-alarm-threshold"

  variables {
    alarms = { thresholds = { memory = 101 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold_negative" {
  command   = plan
  state_key = "wrong-alarm-threshold-negative"

  variables {
    alarms = { thresholds = { connections = -1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_lag_without_global" {
  command   = plan
  state_key = "wrong-alarm-lag-without-global"

  variables {
    alarms = { thresholds = { global_lag = 1000 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_lag_without_replicas" {
  command   = plan
  state_key = "wrong-alarm-lag-without-replicas"

  variables {
    alarms   = { thresholds = { replica_lag = 5 } }
    replicas = 0
  }

  expect_failures = [var.alarms]
}

run "wrong_alert_label" {
  command   = plan
  state_key = "wrong-alert-label"

  variables {
    alerts = { Team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_null" {
  command   = plan
  state_key = "wrong-alert-null"

  variables {
    alerts = { team = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_topic" {
  command   = plan
  state_key = "wrong-alert-topic"

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command   = plan
  state_key = "wrong-alert-event"

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = ["failover"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_events_empty" {
  command   = plan
  state_key = "wrong-alert-events-empty"

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "alert_with_one_event" {
  command = plan

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["deleted"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).detail["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).detail.eventName[0] == "DeleteCluster" && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).detail.eventSource[0] == "memorydb.amazonaws.com"
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}
