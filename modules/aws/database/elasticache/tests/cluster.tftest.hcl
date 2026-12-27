variables {
  type               = "cluster"
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine_version     = "9.1"
  node_type          = "cache.r7g.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  users              = { app = { access_string = "on ~* +@all" } }
}

mock_provider "aws" {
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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_elasticache_replication_group" {
    defaults = {
      id                             = "shop-prod-orders"
      arn                            = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:shop-prod-orders"
      primary_endpoint_address       = "master.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
      reader_endpoint_address        = "replica.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
      configuration_endpoint_address = "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    }
  }

  mock_resource "aws_elasticache_cluster" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws:elasticache:us-east-1:111122223333:cluster:shop-prod-orders"
      cluster_address = "shop-prod-orders.x2e9hv.cfg.use1.cache.amazonaws.com"
    }
  }

  mock_resource "aws_elasticache_global_replication_group" {
    defaults = { global_replication_group_id = "ldgnf-shop-prod-orders" }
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

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws-cn:elasticache:cn-north-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_elasticache_replication_group" {
    defaults = {
      id                             = "shop-prod-orders"
      arn                            = "arn:aws-cn:elasticache:cn-north-1:111122223333:replicationgroup:shop-prod-orders"
      primary_endpoint_address       = "master.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
      reader_endpoint_address        = "replica.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
      configuration_endpoint_address = "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    }
  }

  mock_resource "aws_elasticache_cluster" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws-cn:elasticache:cn-north-1:111122223333:cluster:shop-prod-orders"
      cluster_address = "shop-prod-orders.x2e9hv.cfg.use1.cache.amazonaws.com"
    }
  }

  mock_resource "aws_elasticache_global_replication_group" {
    defaults = { global_replication_group_id = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "no_password"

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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"user\":\"reports\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "plain_password"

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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "abcdefgh12345678" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_elasticache_replication_group" {
    defaults = {
      id                             = "shop-prod-orders"
      arn                            = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:shop-prod-orders"
      primary_endpoint_address       = "master.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
      reader_endpoint_address        = "replica.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
      configuration_endpoint_address = "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    }
  }

  mock_resource "aws_elasticache_cluster" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws:elasticache:us-east-1:111122223333:cluster:shop-prod-orders"
      cluster_address = "shop-prod-orders.x2e9hv.cfg.use1.cache.amazonaws.com"
    }
  }

  mock_resource "aws_elasticache_global_replication_group" {
    defaults = { global_replication_group_id = "ldgnf-shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "disabled_key"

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
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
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

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "rsa_key"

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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "other_region_key"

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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "other_account_key"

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
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"abcdefgh12345678\"}" }
  }

  mock_resource "aws_elasticache_user" {
    defaults = { arn = "arn:aws:elasticache:us-east-1:111122223333:user:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_elasticache_replication_group.this[0].replication_group_id == "shop-prod-orders" && aws_elasticache_replication_group.this[0].engine == "valkey" && aws_elasticache_replication_group.this[0].engine_version == "9.1" && aws_elasticache_replication_group.this[0].node_type == "cache.r7g.large" && aws_elasticache_replication_group.this[0].description == "Cache shop-prod-orders" && aws_elasticache_replication_group.this[0].port == 6379
    error_message = "The cache must run Valkey with the full name."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].cluster_mode == "disabled" && aws_elasticache_replication_group.this[0].num_cache_clusters == 2 && aws_elasticache_replication_group.this[0].automatic_failover_enabled && aws_elasticache_replication_group.this[0].multi_az_enabled
    error_message = "One primary and one replica in two zones by default."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].at_rest_encryption_enabled == "true" && aws_elasticache_replication_group.this[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_elasticache_replication_group.this[0].transit_encryption_enabled && aws_elasticache_replication_group.this[0].transit_encryption_mode == "required"
    error_message = "The cache must use the key of the caller and only TLS."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].snapshot_retention_limit == 1 && aws_elasticache_replication_group.this[0].final_snapshot_identifier == "shop-prod-orders-final-${substr(terraform_data.created.id, 0, 8)}" && aws_elasticache_replication_group.this[0].snapshot_name == null && aws_elasticache_replication_group.this[0].snapshot_arns == null
    error_message = "One day of backups, and a last backup on delete."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].auto_minor_version_upgrade == "false" && aws_elasticache_replication_group.this[0].apply_immediately == false && aws_elasticache_replication_group.this[0].notification_topic_arn == null && length(aws_elasticache_replication_group.this[0].log_delivery_configuration) == 0 && aws_elasticache_replication_group.this[0].network_type == "ipv4" && aws_elasticache_replication_group.this[0].ip_discovery == "ipv4"
    error_message = "No changes of the version by AWS, no logs and no messages."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].security_group_ids == toset(["sg-0a1b2c3d4e5f60001"]) && aws_elasticache_replication_group.this[0].subnet_group_name == "shop-prod-orders-sng" && length(aws_elasticache_subnet_group.this[0].subnet_ids) == 3
    error_message = "The cache must use the network of the caller."
  }

  assert {
    condition     = aws_elasticache_parameter_group.this[0].name == "shop-prod-orders-valkey9" && aws_elasticache_parameter_group.this[0].family == "valkey9" && length(aws_elasticache_parameter_group.this[0].parameter) == 0 && aws_elasticache_replication_group.this[0].parameter_group_name == "shop-prod-orders-valkey9"
    error_message = "The cache must have its own parameter group, without settings."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" }) && aws_elasticache_subnet_group.this[0].tags == aws_elasticache_replication_group.this[0].tags && aws_elasticache_parameter_group.this[0].tags == aws_elasticache_replication_group.this[0].tags
    error_message = "Everything must have the governance tags."
  }

  assert {
    condition     = aws_elasticache_user.this["app"].user_id == "shop-prod-orders-app" && aws_elasticache_user.this["app"].user_name == "shop-prod-orders-app" && aws_elasticache_user.this["app"].engine == "valkey" && aws_elasticache_user.this["app"].access_string == "on ~* +@all" && aws_elasticache_user.this["app"].authentication_mode[0].type == "iam"
    error_message = "A user logs in with IAM, and its name is its ID."
  }

  assert {
    condition     = aws_elasticache_user_group.this[0].user_group_id == "shop-prod-orders" && aws_elasticache_user_group.this[0].user_ids == toset(["shop-prod-orders-app"]) && length(aws_elasticache_user.default) == 0 && aws_elasticache_replication_group.this[0].user_group_ids == toset(["shop-prod-orders"])
    error_message = "Only the users of the caller may be in the group, and the cache must use it."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:shop-prod-orders" && output.endpoint == "master.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com" && output.reader_endpoint == "replica.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com" && output.port == 6379 && output.global_id == null && length(output.alarm_arns) == 0
    error_message = "The outputs must name the cache and its addresses."
  }

  assert {
    condition = jsondecode(output.connect_policy_json["app"]) == {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ConnectToCache"
        Effect   = "Allow"
        Action   = ["elasticache:Connect"]
        Resource = ["arn:aws:elasticache:us-east-1:111122223333:replicationgroup:shop-prod-orders", "arn:aws:elasticache:us-east-1:111122223333:user:mocked"]
      }]
    } && output.user_names == tomap({ app = "shop-prod-orders-app" })
    error_message = "The policy must log in at this cache and as this user only."
  }

  assert {
    condition     = length(aws_elasticache_cluster.this) == 0 && length(aws_elasticache_global_replication_group.this) == 0 && length(aws_appautoscaling_target.this) == 0 && length(module.log_group) == 0
    error_message = "Nothing else may exist by default."
  }
}

run "global_first" {
  command   = apply
  state_key = "global"

  variables {
    global   = { create = true }
    replicas = 2
  }

  assert {
    condition     = aws_elasticache_global_replication_group.this[0].global_replication_group_id_suffix == "shop-prod-orders" && aws_elasticache_global_replication_group.this[0].primary_replication_group_id == "shop-prod-orders" && aws_elasticache_global_replication_group.this[0].engine == "valkey" && aws_elasticache_global_replication_group.this[0].engine_version == "9.1" && aws_elasticache_global_replication_group.this[0].cache_node_type == "cache.r7g.large" && aws_elasticache_global_replication_group.this[0].automatic_failover_enabled && aws_elasticache_global_replication_group.this[0].parameter_group_name == "shop-prod-orders-valkey9" && aws_elasticache_global_replication_group.this[0].tags["Name"] == "shop-prod-orders"
    error_message = "The global datastore must have the settings of the first cluster."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].node_type == "cache.r7g.large" && output.global_id == "ldgnf-shop-prod-orders" && aws_elasticache_replication_group.this[0].num_cache_clusters == 3
    error_message = "The first cluster starts with its own size."
  }
}

run "global_sharded" {
  command   = apply
  state_key = "global-shards"

  variables {
    cluster_mode = "enabled"
    global       = { create = true }
    shards       = 2
  }

  assert {
    condition     = aws_elasticache_global_replication_group.this[0].num_node_groups == 2 && aws_elasticache_replication_group.this[0].num_node_groups == 2
    error_message = "The shards belong to the global datastore."
  }
}

run "scaling_on" {
  command   = apply
  state_key = "scaling"

  variables {
    cluster_mode = "enabled"
    shards       = 2
    replicas     = 1
    auto_scaling = { shards = { min = 2, max = 10, metric = "memory", target_percent = 70, scale_in = false }, replicas = { min = 1, max = 5, target_percent = 35 } }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 2 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 1
    error_message = "The cache starts with shards and replicas."
  }

  assert {
    condition     = aws_appautoscaling_target.this["shards"].resource_id == "replication-group/shop-prod-orders" && aws_appautoscaling_target.this["shards"].scalable_dimension == "elasticache:replication-group:NodeGroups" && aws_appautoscaling_target.this["shards"].min_capacity == 2 && aws_appautoscaling_target.this["shards"].max_capacity == 10
    error_message = "The shards must have their limits."
  }

  assert {
    condition     = aws_appautoscaling_target.this["replicas"].scalable_dimension == "elasticache:replication-group:Replicas" && aws_appautoscaling_target.this["replicas"].min_capacity == 1 && aws_appautoscaling_target.this["replicas"].max_capacity == 5
    error_message = "The replicas must have their limits."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["shards"].name == "shop-prod-orders-elasticache-shards" && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].target_value == 70 && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].disable_scale_in && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ElastiCacheDatabaseMemoryUsageCountedForEvictPercentage"
    error_message = "The shards must follow the memory."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["replicas"].target_tracking_scaling_policy_configuration[0].target_value == 35 && !aws_appautoscaling_policy.this["replicas"].target_tracking_scaling_policy_configuration[0].disable_scale_in && aws_appautoscaling_policy.this["replicas"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ElastiCacheReplicaEngineCPUUtilization"
    error_message = "The replicas must follow the CPU of the replicas."
  }
}

run "scaling_schedules" {
  command   = apply
  state_key = "scaling"

  variables {
    cluster_mode = "enabled"
    shards       = 2
    replicas     = 1
    auto_scaling = { shards = { min = 2, max = 10, schedules = { morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 4, max = 20 }, night = { expression = "cron(0 20 * * ? *)", min = 1, max = 2 } } }, replicas = { min = 1, max = 5, target_percent = 35, wait_after_adding_seconds = 0, wait_after_removing_seconds = 900, schedules = { sale = { expression = "at(2027-11-26T06:00:00)", min = 3, max = 5, start = "2027-11-20T00:00:00Z", end = "2027-11-30T00:00:00Z" } } } }
  }

  assert {
    condition     = { for key, action in aws_appautoscaling_scheduled_action.this : key => [action.name, action.schedule, action.timezone, tostring(action.scalable_target_action[0].min_capacity), tostring(action.scalable_target_action[0].max_capacity)] } == { "replicas/sale" = ["shop-prod-orders-elasticache-replicas-sale", "at(2027-11-26T06:00:00)", "UTC", "3", "5"], "shards/morning" = ["shop-prod-orders-elasticache-shards-morning", "cron(0 7 ? * MON-FRI *)", "Europe/Berlin", "4", "20"], "shards/night" = ["shop-prod-orders-elasticache-shards-night", "cron(0 20 * * ? *)", "UTC", "1", "2"] }
    error_message = "The schedules must set their own limits."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["replicas/sale"].start_time == "2027-11-20T00:00:00Z" && aws_appautoscaling_scheduled_action.this["replicas/sale"].end_time == "2027-11-30T00:00:00Z" && aws_appautoscaling_scheduled_action.this["shards/night"].start_time == null && aws_appautoscaling_scheduled_action.this["shards/night"].end_time == null
    error_message = "Only the named schedule may have a first and a last day."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["replicas"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 0 && aws_appautoscaling_policy.this["replicas"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 900 && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 600 && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 600
    error_message = "The waiting times must reach the policy, and AWS decides without them."
  }

  assert {
    condition     = aws_appautoscaling_target.this["shards"].max_capacity == 10 && aws_appautoscaling_scheduled_action.this["replicas/sale"].scalable_dimension == "elasticache:replication-group:Replicas"
    error_message = "The normal limits must stay."
  }
}

run "scaling_small_start" {
  command   = apply
  state_key = "small-start"

  variables {
    cluster_mode = "enabled"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 1
    error_message = "Start with one shard."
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
    cluster_mode           = null
    shards                 = null
    replicas               = null
    memcached              = null
    network_type           = null
    port                   = null
    encryption             = null
    user_group_id          = null
    parameters             = null
    durability             = null
    auto_scaling           = null
    global                 = null
    backup_retention_days  = null
    backup_window          = null
    final_snapshot         = null
    restore                = null
    maintenance_window     = null
    apply_immediately      = null
    logs                   = null
    alarms                 = null
    notification_topic_arn = null
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_cache_clusters == 2 && aws_elasticache_replication_group.this[0].snapshot_retention_limit == 1 && startswith(aws_elasticache_replication_group.this[0].final_snapshot_identifier, "shop-prod-orders-final-") && aws_elasticache_replication_group.this[0].port == 6379 && length(output.alarm_arns) == 0 && length(module.log_group) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    cluster_mode = "enabled"
    users        = { reports = { access_string = "on ~* -@all +@read", password = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf", secret_version_id = null, password_version = null } } }
    auto_scaling = { shards = { min = 1, max = 2, metric = null, target_percent = null, scale_in = null }, replicas = null }
    logs         = { create = null, types = null, retention_days = null }
    alarms       = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_elasticache_user.this["reports"].passwords_wo_version == 1 && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].target_value == 60 && length(module.log_group) == 0 && length(output.alarm_arns) == 0
    error_message = "null fields must use the defaults."
  }
}

run "null_fields_memcached" {
  command   = apply
  state_key = "null_fields_memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    memcached      = { nodes = null, tls = null }
  }

  assert {
    condition     = aws_elasticache_cluster.this[0].num_cache_nodes == 2 && aws_elasticache_cluster.this[0].transit_encryption_enabled
    error_message = "null fields must use the defaults."
  }
}

run "names" {
  command   = apply
  state_key = "names"

  variables {
    name          = "orders-of-all-shops-in-every-country"
    cluster_name  = "a234567890123456789012345678901234567890"
    description   = "Cache of the orders app"
    tags          = { Team = "orders", Name = "wrong" }
    users         = {}
    user_group_id = "company-readers"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].replication_group_id == "a234567890123456789012345678901234567890" && aws_elasticache_replication_group.this[0].description == "Cache of the orders app" && aws_elasticache_replication_group.this[0].tags["Team"] == "orders" && aws_elasticache_replication_group.this[0].tags["Name"] == "shop-prod-orders-of-all-shops-in-every-country"
    error_message = "cluster_name with 40 characters must be the name, and the tag keeps the full name."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].user_group_ids == toset(["company-readers"]) && length(aws_elasticache_user.this) == 0 && length(aws_elasticache_user_group.this) == 0 && length(output.user_names) == 0
    error_message = "With a group of the caller the module makes no user and no group."
  }
}

run "redis" {
  command   = apply
  state_key = "redis"

  variables {
    engine         = "redis"
    engine_version = "7.1"
    node_type      = "cache.t3.micro"
    cluster_name   = "a2345678901234567890123456789012"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].engine == "redis" && aws_elasticache_replication_group.this[0].engine_version == "7.1" && aws_elasticache_parameter_group.this[0].family == "redis7" && aws_elasticache_user_group.this[0].engine == "redis"
    error_message = "Redis OSS must run with its family and group."
  }

  assert {
    condition     = aws_elasticache_user.default[0].user_name == "default" && aws_elasticache_user.default[0].user_id == "a2345678901234567890123456789012-default" && aws_elasticache_user.default[0].access_string == "off ~keys* -@all +get" && aws_elasticache_user.default[0].no_password_required && aws_elasticache_user_group.this[0].user_ids == toset(["a2345678901234567890123456789012-app", "a2345678901234567890123456789012-default"])
    error_message = "The group must have a default user that is off."
  }
}

run "one_node" {
  command   = apply
  state_key = "one_node"

  variables {
    replicas              = 0
    node_type             = "cache.t4g.micro"
    subnet_ids            = ["subnet-0a1b2c3d"]
    engine_version        = "7.2"
    backup_retention_days = 0
    final_snapshot        = false
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_cache_clusters == 1 && aws_elasticache_replication_group.this[0].automatic_failover_enabled == false && aws_elasticache_replication_group.this[0].multi_az_enabled == false && aws_elasticache_replication_group.this[0].snapshot_retention_limit == 0 && aws_elasticache_replication_group.this[0].final_snapshot_identifier == null && aws_elasticache_parameter_group.this[0].family == "valkey7"
    error_message = "A single node works, without backups if the caller wants."
  }
}

run "most_replicas" {
  command   = apply
  state_key = "most_replicas"

  variables {
    replicas = 5
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_cache_clusters == 6 && aws_elasticache_replication_group.this[0].automatic_failover_enabled && aws_elasticache_replication_group.this[0].multi_az_enabled
    error_message = "Five replicas are the most."
  }
}

run "sharded" {
  command   = apply
  state_key = "sharded"

  variables {
    cluster_mode = "enabled"
    shards       = 3
    replicas     = 2
    parameters   = { maxmemory-policy = "allkeys-lru" }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].cluster_mode == "enabled" && aws_elasticache_replication_group.this[0].num_node_groups == 3 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 2 && aws_elasticache_replication_group.this[0].automatic_failover_enabled
    error_message = "Three shards with two replicas each."
  }

  assert {
    condition     = aws_elasticache_parameter_group.this[0].name == "shop-prod-orders-valkey9-cluster" && { for parameter in aws_elasticache_parameter_group.this[0].parameter : parameter.name => parameter.value } == { cluster-enabled = "yes", maxmemory-policy = "allkeys-lru" }
    error_message = "The parameter group must turn the shards on."
  }

  assert {
    condition     = output.endpoint == "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com" && output.reader_endpoint == null
    error_message = "Clients of a cluster need the configuration endpoint."
  }
}

run "sharded_smallest" {
  command   = apply
  state_key = "sharded_smallest"

  variables {
    cluster_mode = "enabled"
    replicas     = 0
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 1 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 0 && aws_elasticache_replication_group.this[0].automatic_failover_enabled
    error_message = "One shard without a replica works, and AWS wants the failover on."
  }
}

run "sharded_largest" {
  command   = apply
  state_key = "sharded_largest"

  variables {
    cluster_mode = "enabled"
    shards       = 500
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 500
    error_message = "500 shards are the most."
  }
}

run "compatible" {
  command   = apply
  state_key = "compatible"

  variables {
    cluster_mode = "compatible"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].cluster_mode == "compatible" && aws_elasticache_replication_group.this[0].num_cache_clusters == 2 && aws_elasticache_parameter_group.this[0].name == "shop-prod-orders-valkey9-cluster" && output.endpoint == "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    error_message = "The step between must already use the parameter group and endpoint of a cluster."
  }
}

run "data_tiering" {
  command   = apply
  state_key = "data_tiering"

  variables {
    node_type  = "cache.r7gd.xlarge"
    alarms     = { create = true }
    parameters = { maxmemory-policy = "volatile-lfu" }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].data_tiering_enabled && local.alarms["memory"].metric_name == "DatabaseCapacityUsageCountedForEvictPercentage"
    error_message = "A type with gd needs data tiering, and the alarm must count the disk too."
  }
}

run "durability_sync" {
  command   = apply
  state_key = "durability_sync"

  variables {
    cluster_mode = "enabled"
    durability   = "sync"
    alarms       = { create = true }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].durability == "sync" && contains(keys(local.alarms), "durability_lag_0001-001") == false
    error_message = "The way to keep writes must reach AWS, and only async needs the alarm."
  }
}

run "durability_async" {
  command   = apply
  state_key = "durability_async"

  variables {
    cluster_mode = "enabled"
    durability   = "async"
    alarms       = { create = true }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].durability == "async" && contains(keys(local.alarms), "durability_lag_0001-001") == true
    error_message = "The way to keep writes must reach AWS, and only async needs the alarm."
  }
}

run "durability_disabled" {
  command   = apply
  state_key = "durability_disabled"

  variables {
    cluster_mode = "enabled"
    durability   = "disabled"
    alarms       = { create = true }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].durability == "disabled" && contains(keys(local.alarms), "durability_lag_0001-001") == false
    error_message = "The way to keep writes must reach AWS, and only async needs the alarm."
  }
}

run "network" {
  command   = apply
  state_key = "network"

  variables {
    network_type = "ipv6"
    port         = 7000
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].network_type == "ipv6" && aws_elasticache_replication_group.this[0].ip_discovery == "ipv6" && aws_elasticache_replication_group.this[0].port == 7000 && output.port == 7000
    error_message = "IPv6 and the own port must reach AWS."
  }
}

run "dual_stack" {
  command   = apply
  state_key = "dual_stack"

  variables {
    network_type = "dual_stack"
    port         = 65535
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].network_type == "dual_stack" && aws_elasticache_replication_group.this[0].ip_discovery == "ipv4" && aws_elasticache_replication_group.this[0].port == 65535
    error_message = "With both kinds of addresses clients find the nodes over IPv4."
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
    condition     = aws_elasticache_replication_group.this[0].kms_key_id == null && aws_elasticache_replication_group.this[0].at_rest_encryption_enabled == "true" && length(data.aws_kms_key.this) == 0 && length(module.log_group) == 2
    error_message = "With the key of AWS the cache is still encrypted."
  }
}

run "restore_snapshot" {
  command   = apply
  state_key = "restore_snapshot"

  variables {
    restore = { snapshot_name = "shop-prod-orders-final" }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].snapshot_name == "shop-prod-orders-final" && aws_elasticache_replication_group.this[0].snapshot_arns == null
    error_message = "The new cache must be filled from the snapshot."
  }
}

run "restore_file" {
  command   = apply
  state_key = "restore_file"

  variables {
    restore = { s3_arns = ["arn:aws:s3:::shop-backups/orders.rdb"] }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].snapshot_arns == toset(["arn:aws:s3:::shop-backups/orders.rdb"]) && aws_elasticache_replication_group.this[0].snapshot_name == null
    error_message = "The new cache must be filled from the file."
  }
}

run "password_user" {
  command   = apply
  state_key = "password_user"

  variables {
    users = {
      reports = {
        access_string = "on ~reports:* -@all +@read +@connection"
        password      = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf", secret_version_id = "11111111-1111-4111-8111-111111111111", password_version = 3 }
      }
      app = { access_string = "on ~* +@all" }
    }
  }

  assert {
    condition     = aws_elasticache_user.this["reports"].passwords_wo_version == 3 && aws_elasticache_user.this["app"].passwords_wo_version == null && toset(keys(output.connect_policy_json)) == toset(["app"]) && toset(keys(output.user_names)) == toset(["app", "reports"])
    error_message = "Only this user has a password, sent as version 3, and it needs no IAM policy."
  }
}

run "password_without_json" {
  command   = apply
  state_key = "password_without_json"
  providers = {
    aws = aws.plain_password
  }

  variables {
    users = {
      reports = {
        access_string = "on ~reports:* -@all +@read +@connection"
        password      = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf", secret_version_id = "11111111-1111-4111-8111-111111111111", password_version = 3 }
      }
      app = { access_string = "on ~* +@all" }
    }
  }

  assert {
    condition     = aws_elasticache_user.this["reports"].passwords_wo_version == 3
    error_message = "A secret with only the password works too."
  }
}

run "password_missing_in_secret" {
  command = plan
  providers = {
    aws = aws.no_password
  }

  variables {
    users = {
      reports = {
        access_string = "on ~reports:* -@all +@read +@connection"
        password      = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf", secret_version_id = "11111111-1111-4111-8111-111111111111", password_version = 3 }
      }
      app = { access_string = "on ~* +@all" }
    }
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.user]
}

run "memcached" {
  command   = apply
  state_key = "memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    alarms         = { create = true }
  }

  assert {
    condition     = aws_elasticache_cluster.this[0].cluster_id == "shop-prod-orders" && aws_elasticache_cluster.this[0].engine == "memcached" && aws_elasticache_cluster.this[0].engine_version == "1.6.22" && aws_elasticache_cluster.this[0].num_cache_nodes == 2 && aws_elasticache_cluster.this[0].az_mode == "cross-az" && aws_elasticache_cluster.this[0].transit_encryption_enabled && aws_elasticache_cluster.this[0].port == 11211 && aws_elasticache_cluster.this[0].node_type == "cache.r7g.large"
    error_message = "Two nodes in two zones with TLS."
  }

  assert {
    condition     = aws_elasticache_parameter_group.this[0].name == "shop-prod-orders-memcached1-6" && aws_elasticache_parameter_group.this[0].family == "memcached1.6" && aws_elasticache_cluster.this[0].parameter_group_name == "shop-prod-orders-memcached1-6" && aws_elasticache_cluster.this[0].subnet_group_name == "shop-prod-orders-sng" && aws_elasticache_cluster.this[0].security_group_ids == toset(["sg-0a1b2c3d4e5f60001"]) && aws_elasticache_cluster.this[0].tags["Name"] == "shop-prod-orders"
    error_message = "Memcached must use its own groups."
  }

  assert {
    condition     = length(aws_elasticache_replication_group.this) == 0 && length(aws_elasticache_user_group.this) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "Memcached has no users and no key."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:elasticache:us-east-1:111122223333:cluster:shop-prod-orders" && output.endpoint == "shop-prod-orders.x2e9hv.cfg.use1.cache.amazonaws.com" && output.reader_endpoint == null && output.port == 11211 && length(output.user_names) == 0 && length(output.connect_policy_json) == 0
    error_message = "The outputs must name the discovery endpoint."
  }

  assert {
    condition     = keys(local.alarms) == ["cpu"] && local.alarms["cpu"].threshold == 90 && local.alarms["cpu"].dimensions == { CacheClusterId = "shop-prod-orders" }
    error_message = "Memcached has one default alarm for the whole cluster."
  }
}

run "memcached_options" {
  command   = apply
  state_key = "memcached_options"

  variables {
    engine                 = "memcached"
    encryption             = "off"
    kms_key_arn            = null
    users                  = {}
    memcached              = { nodes = 1, tls = false }
    engine_version         = "1.6.6"
    node_type              = "cache.t4g.micro"
    subnet_ids             = ["subnet-0a1b2c3d"]
    network_type           = "dual_stack"
    port                   = 11300
    parameters             = { max_item_size = "2097152" }
    maintenance_window     = "sun:03:00-sun:04:00"
    apply_immediately      = true
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    alarms                 = { create = true, thresholds = { connections = 1000, evictions = 0 } }
  }

  assert {
    condition     = aws_elasticache_cluster.this[0].num_cache_nodes == 1 && aws_elasticache_cluster.this[0].az_mode == "single-az" && aws_elasticache_cluster.this[0].transit_encryption_enabled == false && aws_elasticache_cluster.this[0].network_type == "dual_stack" && aws_elasticache_cluster.this[0].ip_discovery == "ipv4" && aws_elasticache_cluster.this[0].port == 11300 && aws_elasticache_cluster.this[0].maintenance_window == "sun:03:00-sun:04:00" && aws_elasticache_cluster.this[0].apply_immediately && aws_elasticache_cluster.this[0].notification_topic_arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    error_message = "Every option must reach the cluster."
  }

  assert {
    condition     = { for parameter in aws_elasticache_parameter_group.this[0].parameter : parameter.name => parameter.value } == { max_item_size = "2097152" } && toset(keys(output.alarm_arns)) == toset(["connections", "cpu", "evictions"])
    error_message = "Settings and alarms must work for Memcached."
  }
}

run "memcached_most_nodes" {
  command   = apply
  state_key = "memcached_most_nodes"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    memcached      = { nodes = 60 }
  }

  assert {
    condition     = aws_elasticache_cluster.this[0].num_cache_nodes == 60
    error_message = "60 nodes are the most."
  }
}

run "global_second" {
  command   = apply
  state_key = "global_second"

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
    alarms         = { create = true, thresholds = { global_lag = 5 } }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].global_replication_group_id == "ldgnf-shop-prod-orders" && aws_elasticache_replication_group.this[0].num_cache_clusters == 2 && aws_elasticache_replication_group.this[0].automatic_failover_enabled && aws_elasticache_replication_group.this[0].multi_az_enabled && aws_elasticache_replication_group.this[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_elasticache_replication_group.this[0].user_group_ids == toset(["shop-prod-orders"])
    error_message = "The second cluster joins with its own key and users."
  }

  assert {
    condition     = length(aws_elasticache_parameter_group.this) == 0 && length(aws_elasticache_global_replication_group.this) == 0 && local.alarms["global_lag"].dimensions == { ReplicationGroupId = "shop-prod-orders" } && local.alarms["global_lag"].threshold == 5
    error_message = "The settings come from the first cluster, and the lag has an alarm."
  }
}

run "global_second_sharded" {
  command   = apply
  state_key = "global_second_sharded"

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
    cluster_mode   = "enabled"
    replicas       = 1
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].replicas_per_node_group == 1 && output.endpoint == "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    error_message = "The number of shards comes from the first cluster."
  }
}

run "scaling_cpu" {
  command   = apply
  state_key = "scaling_cpu"

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 500 } }
  }

  assert {
    condition     = aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ElastiCachePrimaryEngineCPUUtilization" && length(aws_appautoscaling_target.this) == 1
    error_message = "The shards follow the CPU by default, and the replicas stay fixed."
  }
}

run "scaling_disk" {
  command   = apply
  state_key = "scaling_disk"

  variables {
    cluster_mode = "enabled"
    node_type    = "cache.r6gd.2xlarge"
    auto_scaling = { shards = { min = 1, max = 3, metric = "memory" } }
  }

  assert {
    condition     = aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ElastiCacheDatabaseCapacityUsageCountedForEvictPercentage"
    error_message = "With data tiering the disk counts too."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    tags                   = { Team = "orders" }
    backup_retention_days  = 35
    backup_window          = "23:30-00:30"
    maintenance_window     = "sun:23:30-mon:00:30"
    apply_immediately      = true
    logs                   = { create = true, types = ["engine", "slow"], retention_days = 7 }
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    parameters             = { slowlog-log-slower-than = "5000" }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      disabled      = ["traffic"]
      thresholds    = { denied_commands = 0, connections = 1000, evictions = 100, denied_keys = 0, memory = 70 }
    }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].snapshot_retention_limit == 35 && aws_elasticache_replication_group.this[0].snapshot_window == "23:30-00:30" && aws_elasticache_replication_group.this[0].maintenance_window == "sun:23:30-mon:00:30" && aws_elasticache_replication_group.this[0].apply_immediately && aws_elasticache_replication_group.this[0].notification_topic_arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" && { for parameter in aws_elasticache_parameter_group.this[0].parameter : parameter.name => parameter.value } == { slowlog-log-slower-than = "5000" }
    error_message = "Every option must reach the cache."
  }

  assert {
    condition     = { for log in aws_elasticache_replication_group.this[0].log_delivery_configuration : log.log_type => [log.destination, log.destination_type, log.log_format] } == { engine-log = ["/aws/vendedlogs/elasticache/shop-prod-orders/engine", "cloudwatch-logs", "json"], slow-log = ["/aws/vendedlogs/elasticache/shop-prod-orders/slow", "cloudwatch-logs", "json"] } && module.log_group["slow"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "Both logs must go to their own encrypted group."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["login_failures_001", "login_failures_002", "denied_commands_001", "denied_commands_002", "connections_001", "connections_002", "cpu_001", "cpu_002", "engine_cpu", "evictions_001", "evictions_002", "denied_keys_001", "denied_keys_002", "memory", "replica_lag_001", "replica_lag_002"])
    error_message = "All alarms must exist for the cache and for each node, except the disabled one."
  }

  assert {
    condition = {
      for key, alarm in local.alarms : key => [alarm.metric_name, alarm.statistic, alarm.threshold] if !endswith(key, "_002")
      } == {
      login_failures_001  = ["AuthenticationFailures", "Sum", 0]
      denied_commands_001 = ["CommandAuthorizationFailures", "Sum", 0]
      connections_001     = ["CurrConnections", "Maximum", 1000]
      cpu_001             = ["CPUUtilization", "Maximum", 45]
      engine_cpu          = ["EngineCPUUtilization", "Maximum", 90]
      evictions_001       = ["Evictions", "Sum", 100]
      denied_keys_001     = ["KeyAuthorizationFailures", "Sum", 0]
      memory              = ["DatabaseMemoryUsageCountedForEvictPercentage", "Maximum", 70]
      replica_lag_001     = ["ReplicationLag", "Maximum", 30]
    }
    error_message = "Each alarm needs its metric and threshold."
  }

  assert {
    condition     = local.alarms["engine_cpu"].dimensions == { ReplicationGroupId = "shop-prod-orders" } && local.alarms["cpu_002"].dimensions == { CacheClusterId = "shop-prod-orders-002" } && alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/ElastiCache" && alarm.period == 60 && alarm.datapoints_to_alarm == 3 && alarm.evaluation_periods == 5 && alarm.comparison_operator == "GreaterThanThreshold"])
    error_message = "The alarms must watch this cache and its nodes."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  assert {
    condition     = length(output.alarm_arns) == 0 && length(module.log_group) == 0 && length(aws_elasticache_replication_group.this[0].log_delivery_configuration) == 0 && aws_elasticache_replication_group.this[0].notification_topic_arn == null && aws_elasticache_replication_group.this[0].snapshot_retention_limit == 1
    error_message = "Without the options only the cache stays."
  }
}

run "alarms_by_default" {
  command   = apply
  state_key = "alarms_by_default"

  variables {
    cluster_mode = "enabled"
    node_type    = "cache.m7g.xlarge"
    shards       = 2
    alarms       = { create = true }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(flatten([["engine_cpu", "memory"], [for key in ["login_failures", "cpu", "replica_lag", "traffic"] : [for node in ["0001-001", "0001-002", "0002-001", "0002-002"] : "${key}_${node}"]]])) && local.alarms["cpu_0002-001"].threshold == 90 && local.alarms["traffic_0001-002"].threshold == 0 && local.alarms["traffic_0001-002"].metric_name == "TrafficManagementActive"
    error_message = "Every node of every shard needs its alarms, with a higher CPU limit for larger nodes."
  }
}

run "keep_first" {
  command   = apply
  state_key = "keep"

  assert {
    condition     = terraform_data.created.output.joined == false && terraform_data.created.output.memcached == false && terraform_data.created.output.region == "us-east-1"
    error_message = "The module must remember what makes another resource."
  }
}

run "keep_refuses_type" {
  command   = plan
  state_key = "keep"

  variables {
    type           = "serverless"
    engine_version = "9"
    node_type      = null
  }

  expect_failures = [terraform_data.created]
}

run "keep_refuses_kms_key" {
  command   = plan
  state_key = "keep"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_refuses_name" {
  command   = plan
  state_key = "keep"

  variables {
    name = "invoices"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_refuses_network" {
  command   = plan
  state_key = "keep"

  variables {
    network_type = "dual_stack"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_refuses_port" {
  command   = plan
  state_key = "keep"

  variables {
    port = 7000
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_refuses_durability" {
  command   = plan
  state_key = "keep"

  variables {
    cluster_mode = "enabled"
    durability   = "sync"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_refuses_disk" {
  command   = plan
  state_key = "keep"

  variables {
    node_type = "cache.r7gd.xlarge"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_refuses_engine" {
  command   = plan
  state_key = "keep"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
  }

  expect_failures = [terraform_data.created]
}

run "keep_refuses_join" {
  command   = plan
  state_key = "keep"

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
  }

  expect_failures = [terraform_data.created]
}

run "keep_refuses_region" {
  command   = plan
  state_key = "keep"
  providers = {
    aws = aws.china
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [terraform_data.created]
}

run "keep_refuses_aws_key" {
  command   = plan
  state_key = "keep"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_durability_first" {
  command   = apply
  state_key = "keep-durability"

  variables {
    cluster_mode = "enabled"
    durability   = "sync"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].durability == "sync"
    error_message = "Start with durability."
  }
}

run "keep_durability_refuses_none" {
  command   = plan
  state_key = "keep-durability"

  variables {
    cluster_mode = "enabled"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "keep_afterwards" {
  command   = apply
  state_key = "keep"

  variables {
    node_type      = "cache.r7g.xlarge"
    engine_version = "9.2"
    replicas       = 2
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].node_type == "cache.r7g.xlarge" && aws_elasticache_replication_group.this[0].engine_version == "9.2" && aws_elasticache_replication_group.this[0].num_cache_clusters == 3
    error_message = "A refused change must change nothing, and the other changes work."
  }
}

run "keep_memcached_first" {
  command   = apply
  state_key = "keep-memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
  }

  assert {
    condition     = aws_elasticache_cluster.this[0].num_cache_nodes == 2
    error_message = "Start with Memcached."
  }
}

run "keep_memcached_refuses_size" {
  command   = plan
  state_key = "keep-memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    node_type      = "cache.r7g.xlarge"
  }

  expect_failures = [aws_elasticache_cluster.this]
}

run "keep_memcached_refuses_port" {
  command   = plan
  state_key = "keep-memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    port           = 11300
  }

  expect_failures = [aws_elasticache_cluster.this]
}

run "keep_memcached_refuses_tls" {
  command   = plan
  state_key = "keep-memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    memcached      = { tls = false }
  }

  expect_failures = [aws_elasticache_cluster.this]
}

run "upgrade_redis" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine         = "redis"
    engine_version = "7.1"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].engine == "redis" && length(aws_elasticache_user.default) == 1
    error_message = "Start with Redis OSS."
  }
}

run "upgrade_to_valkey" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine_version = "8.2"
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].engine == "valkey" && aws_elasticache_replication_group.this[0].engine_version == "8.2" && aws_elasticache_parameter_group.this[0].family == "valkey8" && aws_elasticache_user_group.this[0].engine == "valkey" && length(aws_elasticache_user.default) == 0 && aws_elasticache_user.this["app"].engine == "redis"
    error_message = "The users stay as they are, and the group changes and loses the default user."
  }
}

run "china" {
  command   = apply
  state_key = "china"
  providers = {
    aws = aws.china
  }

  variables {
    kms_key_arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    notification_topic_arn = "arn:aws-cn:sns:cn-north-1:111122223333:shop-prod-alerts"
    logs                   = { create = true }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].notification_topic_arn == "arn:aws-cn:sns:cn-north-1:111122223333:shop-prod-alerts" && length(module.log_group) == 2
    error_message = "The module must work in another partition."
  }
}

run "global_larger" {
  command   = apply
  state_key = "global"

  variables {
    global    = { create = true }
    node_type = "cache.r7g.xlarge"
    replicas  = 2
  }

  assert {
    condition     = aws_elasticache_global_replication_group.this[0].cache_node_type == "cache.r7g.xlarge" && aws_elasticache_replication_group.this[0].node_type == "cache.r7g.large"
    error_message = "A new size goes to the global datastore, which changes all clusters."
  }
}

run "global_off" {
  command   = apply
  state_key = "global"

  variables {
    replicas = 2
  }

  assert {
    condition     = length(aws_elasticache_global_replication_group.this) == 0 && output.global_id == null
    error_message = "Without global.create the global datastore is gone and the cluster stays."
  }
}

run "global_more_shards" {
  command   = apply
  state_key = "global-shards"

  variables {
    cluster_mode = "enabled"
    global       = { create = true }
    shards       = 4
  }

  assert {
    condition     = aws_elasticache_global_replication_group.this[0].num_node_groups == 4 && aws_elasticache_replication_group.this[0].num_node_groups == 2
    error_message = "More shards go to the global datastore, not to the cluster."
  }
}

run "scaling_keeps_the_number" {
  command   = apply
  state_key = "scaling"

  variables {
    cluster_mode = "enabled"
    shards       = 5
    replicas     = 3
    auto_scaling = { shards = { min = 2, max = 10, metric = "memory", target_percent = 70, scale_in = false }, replicas = { min = 1, max = 5, target_percent = 35 } }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 2 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 1 && !local.first_apply
    error_message = "After the first apply only auto scaling changes the numbers."
  }
}

run "scaling_off" {
  command   = apply
  state_key = "scaling"

  variables {
    cluster_mode = "enabled"
    shards       = 4
    replicas     = 2
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 4 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 2 && length(aws_appautoscaling_target.this) == 0 && length(aws_appautoscaling_policy.this) == 0
    error_message = "Without auto scaling the numbers of the caller count again."
  }
}

run "scaling_on_again" {
  command   = apply
  state_key = "scaling"

  variables {
    cluster_mode = "enabled"
    shards       = 2
    replicas     = 1
    auto_scaling = { shards = { min = 2, max = 10, metric = "memory", target_percent = 70, scale_in = false }, replicas = { min = 1, max = 5, target_percent = 35 } }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 4 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 2 && length(aws_appautoscaling_target.this) == 2
    error_message = "Turning it on for a running cache must keep its numbers."
  }
}

run "scaling_numbers_again" {
  command   = apply
  state_key = "small-start"

  plan_options {
    replace = [terraform_data.created]
  }

  variables {
    cluster_mode = "enabled"
    shards       = 2
    replicas     = 1
    auto_scaling = { shards = { min = 2, max = 10, metric = "memory", target_percent = 70, scale_in = false }, replicas = { min = 1, max = 5, target_percent = 35 } }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 2 && aws_elasticache_replication_group.this[0].replicas_per_node_group == 1 && terraform_data.created.id != run.scaling_small_start.id
    error_message = "Replacing terraform_data.created must send the numbers again."
  }
}

run "wrong_disabled_key" {
  command = plan
  providers = {
    aws = aws.disabled_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_aws_managed_key" {
  command = plan
  providers = {
    aws = aws.aws_managed_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_rsa_key" {
  command = plan
  providers = {
    aws = aws.rsa_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_other_region_key" {
  command = plan
  providers = {
    aws = aws.other_region_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_other_account_key" {
  command = plan
  providers = {
    aws = aws.other_account_key
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_secret_region" {
  command = plan

  variables {
    users = { reports = { access_string = "on ~* -@all +@read", password = { secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-reports-AbCdEf" } } }
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "wrong_topic_region" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "wrong_topic_account" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:444455556666:alerts"
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "wrong_topic_account_memcached" {
  command = plan

  variables {
    engine                 = "memcached"
    engine_version         = "1.6.22"
    encryption             = "off"
    kms_key_arn            = null
    users                  = {}
    notification_topic_arn = "arn:aws:sns:us-east-1:444455556666:alerts"
  }

  expect_failures = [aws_elasticache_cluster.this]
}

run "wrong_application_letters" {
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

run "wrong_name_letters" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name         = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    cluster_name = "shop-prod-orders"
  }

  expect_failures = [var.name]
}

run "wrong_cluster_name_long" {
  command = plan

  variables {
    name = "orders-of-all-shops-in-every-country"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_letters" {
  command = plan

  variables {
    cluster_name = "shop--orders"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "aws:team" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "wrong_description_long" {
  command = plan

  variables {
    description = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.description]
}

run "wrong_engine" {
  command = plan

  variables {
    engine = "mysql"
  }

  expect_failures = [var.engine]
}

run "wrong_version_missing" {
  command = plan

  variables {
    engine_version = null
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_with_join" {
  command = plan

  variables {
    engine_version = "9.1"
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_valkey_major" {
  command = plan

  variables {
    engine_version = "9"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_valkey_old" {
  command = plan

  variables {
    engine_version = "7.1"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_redis_extended" {
  command = plan

  variables {
    engine         = "redis"
    engine_version = "6.2"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_memcached_old" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.5.16"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
  }

  expect_failures = [var.engine_version]
}

run "wrong_node_missing" {
  command = plan

  variables {
    node_type = null
  }

  expect_failures = [var.node_type]
}

run "wrong_node_with_join" {
  command = plan

  variables {
    engine_version = null
    global         = { id = "ldgnf-shop-prod-orders" }
  }

  expect_failures = [var.node_type]
}

run "wrong_node" {
  command = plan

  variables {
    node_type = "r7g.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_old" {
  command = plan

  variables {
    node_type = "cache.r4.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_retired" {
  command = plan

  variables {
    node_type = "cache.t2.micro"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_redis" {
  command = plan

  variables {
    engine         = "redis"
    engine_version = "7.1"
    node_type      = "cache.r8g.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_redis_disk" {
  command = plan

  variables {
    engine         = "redis"
    engine_version = "7.1"
    node_type      = "cache.r7gd.xlarge"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    node_type      = "cache.r6gd.xlarge"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_global" {
  command = plan

  variables {
    node_type = "cache.t4g.medium"
    global    = { create = true }
  }

  expect_failures = [var.node_type]
}

run "wrong_cluster_mode" {
  command = plan

  variables {
    cluster_mode = "on"
  }

  expect_failures = [var.cluster_mode]
}

run "wrong_cluster_mode_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    cluster_mode   = "enabled"
  }

  expect_failures = [var.cluster_mode]
}

run "wrong_shards_zero" {
  command = plan

  variables {
    cluster_mode = "enabled"
    shards       = 0
  }

  expect_failures = [var.shards]
}

run "wrong_shards_many" {
  command = plan

  variables {
    cluster_mode = "enabled"
    shards       = 501
  }

  expect_failures = [var.shards]
}

run "wrong_shards_decimal" {
  command = plan

  variables {
    cluster_mode = "enabled"
    shards       = 1.5
  }

  expect_failures = [var.shards]
}

run "wrong_shards_without_mode" {
  command = plan

  variables {
    shards = 2
  }

  expect_failures = [var.shards]
}

run "wrong_shards_join" {
  command = plan

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
    cluster_mode   = "enabled"
    shards         = 2
  }

  expect_failures = [var.shards]
}

run "wrong_replicas_negative" {
  command = plan

  variables {
    replicas = -1
  }

  expect_failures = [var.replicas]
}

run "wrong_replicas_many" {
  command = plan

  variables {
    replicas = 6
  }

  expect_failures = [var.replicas]
}

run "wrong_replicas_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    replicas       = 1
  }

  expect_failures = [var.replicas]
}

run "wrong_memcached_for_valkey" {
  command = plan

  variables {
    memcached = {}
  }

  expect_failures = [var.memcached]
}

run "wrong_memcached_no_node" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    memcached      = { nodes = 0 }
  }

  expect_failures = [var.memcached]
}

run "wrong_memcached_many" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    memcached      = { nodes = 61 }
  }

  expect_failures = [var.memcached]
}

run "wrong_memcached_tls" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.6"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
  }

  expect_failures = [var.memcached]
}

run "wrong_compatible_one_node" {
  command = plan

  variables {
    cluster_mode = "compatible"
    replicas     = 0
  }

  expect_failures = [var.cluster_mode]
}

run "wrong_subnet_one_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    subnet_ids     = ["subnet-0a1b2c3d"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-1", "subnet-2"]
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

run "wrong_subnet_none" {
  command = plan

  variables {
    subnet_ids = []
    replicas   = 0
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnet_many" {
  command = plan

  variables {
    subnet_ids = [for number in range(10, 31) : "subnet-0a1b2c${number}"]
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

run "wrong_group" {
  command = plan

  variables {
    security_group_ids = ["default"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_group_missing" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_group_twice" {
  command = plan

  variables {
    security_group_ids = ["sg-0a1b2c3d", "sg-0a1b2c3d"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_network_type" {
  command = plan

  variables {
    network_type = "ipv5"
  }

  expect_failures = [var.network_type]
}

run "wrong_network_type_global" {
  command = plan

  variables {
    network_type = "dual_stack"
    global       = { create = true }
  }

  expect_failures = [var.network_type]
}

run "wrong_port_low" {
  command = plan

  variables {
    port = 0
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

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "wrong_encryption_off" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "wrong_encryption_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    users          = {}
  }

  expect_failures = [var.encryption]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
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

run "wrong_users_missing" {
  command = plan

  variables {
    users = {}
  }

  expect_failures = [var.users]
}

run "wrong_users_and_group" {
  command = plan

  variables {
    user_group_id = "company-readers"
  }

  expect_failures = [var.users]
}

run "wrong_users_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
  }

  expect_failures = [var.users]
}

run "wrong_group_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    user_group_id  = "company-readers"
  }

  expect_failures = [var.users]
}

run "wrong_users_many" {
  command = plan

  variables {
    users = { for number in range(100) : "u${number}" => { access_string = "on ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_label" {
  command = plan

  variables {
    users = { App = { access_string = "on ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_default" {
  command = plan

  variables {
    users = { default = { access_string = "on ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_long" {
  command = plan

  variables {
    users = { a-label-with-26-characters = { access_string = "on ~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_redis_name_long" {
  command = plan

  variables {
    engine         = "redis"
    engine_version = "7.1"
    cluster_name   = "a23456789012345678901234567890123"
  }

  expect_failures = [var.users]
}

run "wrong_user_not_on" {
  command = plan

  variables {
    users = { app = { access_string = "~* +@all" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_without_all" {
  command = plan

  variables {
    users = { app = { access_string = "on ~* +@read" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_nopass" {
  command = plan

  variables {
    users = { app = { access_string = "on ~* +@all nopass" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_plain_password" {
  command = plan

  variables {
    users = { app = { access_string = "on ~* +@all >secret" } }
  }

  expect_failures = [var.users]
}

run "wrong_user_secret" {
  command = plan

  variables {
    users = { app = { access_string = "on ~* +@all", password = { secret_arn = "shop-prod-reports" } } }
  }

  expect_failures = [var.users]
}

run "wrong_user_password_version" {
  command = plan

  variables {
    users = { app = { access_string = "on ~* +@all", password = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf", password_version = 0 } } }
  }

  expect_failures = [var.users]
}

run "wrong_user_group" {
  command = plan

  variables {
    users         = {}
    user_group_id = "company readers"
  }

  expect_failures = [var.user_group_id]
}

run "wrong_parameter_cluster" {
  command = plan

  variables {
    parameters = { cluster-enabled = "yes" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_null" {
  command = plan

  variables {
    parameters = { maxmemory-policy = null }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_disk" {
  command = plan

  variables {
    node_type  = "cache.r7gd.xlarge"
    parameters = { maxmemory-policy = "allkeys-random" }
  }

  expect_failures = [var.parameters]
}

run "wrong_parameter_join" {
  command = plan

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
    parameters     = { maxmemory-policy = "allkeys-lru" }
  }

  expect_failures = [var.parameters]
}

run "wrong_durability" {
  command = plan

  variables {
    cluster_mode = "enabled"
    durability   = "always"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_version" {
  command = plan

  variables {
    cluster_mode   = "enabled"
    engine_version = "8.2"
    durability     = "sync"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_redis" {
  command = plan

  variables {
    cluster_mode   = "enabled"
    engine         = "redis"
    engine_version = "7.1"
    durability     = "disabled"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_without_mode" {
  command = plan

  variables {
    durability = "sync"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_one_node" {
  command = plan

  variables {
    cluster_mode = "enabled"
    replicas     = 0
    durability   = "async"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_node" {
  command = plan

  variables {
    cluster_mode = "enabled"
    node_type    = "cache.t4g.medium"
    durability   = "sync"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_disk" {
  command = plan

  variables {
    cluster_mode = "enabled"
    node_type    = "cache.r7gd.xlarge"
    durability   = "sync"
  }

  expect_failures = [var.durability]
}

run "wrong_durability_global" {
  command = plan

  variables {
    cluster_mode = "enabled"
    global       = { create = true }
    durability   = "sync"
  }

  expect_failures = [var.durability]
}

run "wrong_scaling_without_mode" {
  command = plan

  variables {
    auto_scaling = { shards = { min = 1, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_node" {
  command = plan

  variables {
    cluster_mode = "enabled"
    node_type    = "cache.r7g.4xlarge"
    auto_scaling = { shards = { min = 1, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_small_node" {
  command = plan

  variables {
    cluster_mode = "enabled"
    node_type    = "cache.t4g.medium"
    auto_scaling = { shards = { min = 1, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_global" {
  command = plan

  variables {
    cluster_mode = "enabled"
    global       = { create = true }
    auto_scaling = { replicas = { min = 1, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_shards_min" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 0, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_shards_max" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 501 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_shards_order" {
  command = plan

  variables {
    cluster_mode = "enabled"
    shards       = 2
    auto_scaling = { shards = { min = 3, max = 1 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_shards_start" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 2, max = 4 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_shards_null" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = null, max = 4 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_replicas_min" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 0, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_replicas_max" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 1, max = 6 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_replicas_start" {
  command = plan

  variables {
    cluster_mode = "enabled"
    replicas     = 4
    auto_scaling = { replicas = { min = 1, max = 3 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_metric" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 2, metric = "disk" } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_target_shards" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 2, target_percent = 101 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_scaling_target_replicas" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 1, max = 2, target_percent = 71 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_global_both" {
  command = plan

  variables {
    global = { create = true, id = "ldgnf-shop-prod-orders" }
  }

  expect_failures = [var.global]
}

run "wrong_global_empty" {
  command = plan

  variables {
    global = {}
  }

  expect_failures = [var.global]
}

run "wrong_global_id" {
  command = plan

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "shop" }
  }

  expect_failures = [var.global]
}

run "wrong_global_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    global         = { create = true }
  }

  expect_failures = [var.global]
}

run "wrong_retention_high" {
  command = plan

  variables {
    backup_retention_days = 36
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_retention_low" {
  command = plan

  variables {
    backup_retention_days = -1
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_retention_memcached" {
  command = plan

  variables {
    engine                = "memcached"
    engine_version        = "1.6.22"
    encryption            = "off"
    kms_key_arn           = null
    users                 = {}
    backup_retention_days = 1
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_backup_window" {
  command = plan

  variables {
    backup_window = "03:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_backup_window_short" {
  command = plan

  variables {
    backup_window = "03:00-03:30"
  }

  expect_failures = [var.backup_window]
}

run "wrong_backup_window_without_backup" {
  command = plan

  variables {
    backup_window         = "03:00-04:00"
    backup_retention_days = 0
  }

  expect_failures = [var.backup_window]
}

run "wrong_backup_window_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    backup_window  = "03:00-04:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_final_snapshot_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    final_snapshot = true
  }

  expect_failures = [var.final_snapshot]
}

run "wrong_restore_empty" {
  command = plan

  variables {
    restore = {}
  }

  expect_failures = [var.restore]
}

run "wrong_restore_both" {
  command = plan

  variables {
    restore = { snapshot_name = "a", s3_arns = ["arn:aws:s3:::shop-backups/orders.rdb"] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_file" {
  command = plan

  variables {
    restore = { s3_arns = ["s3://shop-backups/orders.rdb"] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_file_sharded" {
  command = plan

  variables {
    cluster_mode = "enabled"
    restore      = { s3_arns = ["arn:aws:s3:::shop-backups/orders.rdb"] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    restore        = { snapshot_name = "a" }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_join" {
  command = plan

  variables {
    engine_version = null
    node_type      = null
    global         = { id = "ldgnf-shop-prod-orders" }
    restore        = { snapshot_name = "a" }
  }

  expect_failures = [var.restore]
}

run "wrong_maintenance_window" {
  command = plan

  variables {
    maintenance_window = "sunday 3 am"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_maintenance_window_short" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-sun:03:30"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_maintenance_window_long" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-mon:04:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_log_type" {
  command = plan

  variables {
    logs = { types = ["audit"] }
  }

  expect_failures = [var.logs]
}

run "wrong_log_no_type" {
  command = plan

  variables {
    logs = { types = [] }
  }

  expect_failures = [var.logs]
}

run "wrong_log_retention" {
  command = plan

  variables {
    logs = { retention_days = 2 }
  }

  expect_failures = [var.logs]
}

run "wrong_logs_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    logs           = { create = true }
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

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { thresholds = { disk = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6.22"
    encryption     = "off"
    kms_key_arn    = null
    users          = {}
    alarms         = { thresholds = { memory = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_global_lag" {
  command = plan

  variables {
    alarms = { thresholds = { global_lag = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_durability_lag" {
  command = plan

  variables {
    alarms = { thresholds = { durability_lag = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_negative" {
  command = plan

  variables {
    alarms = { thresholds = { evictions = -1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_percent" {
  command = plan

  variables {
    alarms = { thresholds = { memory = 101 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_null" {
  command = plan

  variables {
    alarms = { thresholds = { evictions = null } }
  }

  expect_failures = [var.alarms]
}

run "wrong_topic" {
  command = plan

  variables {
    notification_topic_arn = "alerts"
  }

  expect_failures = [var.notification_topic_arn]
}

run "wrong_topic_fifo" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts.fifo"
  }

  expect_failures = [var.notification_topic_arn]
}

run "wrong_schedule_label" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 5, schedules = { "Day 1" = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5 } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_schedule_expression" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 5, schedules = { day = { expression = "0 7 * * *", min = 1, max = 5 } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_schedule_limits" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 5, max = 1 } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_schedule_low" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { shards = { min = 1, max = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 0, max = 5 } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_schedule_replicas" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 1, max = 5, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 6 } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_type_public_access" {
  command = plan

  variables {
    public_access = true
  }

  expect_failures = [var.public_access]
}

run "wrong_type_usage_limits" {
  command = plan

  variables {
    usage_limits = { storage_gb = { max = 1 } }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_type_alerts" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:cache" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_type_restore" {
  command = plan

  variables {
    restore = { snapshot_arns = ["arn:aws:elasticache:us-east-1:111122223333:snapshot:old"] }
  }

  expect_failures = [var.restore]
}

run "wrong_type_backup_window" {
  command = plan

  variables {
    backup_window = "03:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_type_version" {
  command = plan

  variables {
    engine_version = "9"
  }

  expect_failures = [var.engine_version]
}

run "wrong_type_alarm_of_serverless" {
  command = plan

  variables {
    alarms = { thresholds = { ecpu = 50 } }
  }

  expect_failures = [var.alarms]
}

run "type_cluster_makes_no_serverless" {
  command   = apply
  state_key = "type"

  assert {
    condition     = length(aws_elasticache_serverless_cache.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && output.reader_port == output.port
    error_message = "A cluster has nothing of a serverless cache, and one port."
  }
}

run "schedule_day_without_time" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 1, max = 2, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 2, start = "2027-11-20" } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "schedule_end_before_start" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 1, max = 2, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 2, start = "2027-11-30T00:00:00Z", end = "2027-11-20T00:00:00Z" } } } }
  }

  expect_failures = [var.auto_scaling]
}

run "wait_too_long" {
  command = plan

  variables {
    cluster_mode = "enabled"
    auto_scaling = { replicas = { min = 1, max = 2, wait_after_removing_seconds = 86401 } }
  }

  expect_failures = [var.auto_scaling]
}
