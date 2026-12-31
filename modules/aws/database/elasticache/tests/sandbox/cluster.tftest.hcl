provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

variables {
  type              = "cluster"
  application       = "ecc-sbx"
  environment       = "dev"
  name              = "it"
  engine_version    = "8.2"
  node_type         = "cache.t4g.micro"
  final_snapshot    = false
  apply_immediately = true
  users             = { app = { access_string = "on ~* +@all" } }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    name       = "vpc"
    cidr_block = "10.92.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { cache = { type = "isolated", cidr_blocks = { us-east-1a = "10.92.0.0/24", us-east-1b = "10.92.1.0/24" } } }
  }
}

run "setup_vpc_ireland" {
  state_key = "vpc-ireland"

  providers = {
    aws = aws.ireland
  }

  module {
    source = "../../network/vpc"
  }

  variables {
    name       = "vpc"
    cidr_block = "10.93.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { cache = { type = "isolated", cidr_blocks = { eu-west-1a = "10.93.0.0/24", eu-west-1b = "10.93.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../network/security-group"
  }

  variables {
    name        = "cache"
    description = "ElastiCache sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.92.0.0/16", from_port = 6379 } }
  }
}

run "setup_security_group_ireland" {
  state_key = "security-group-ireland"

  providers = {
    aws = aws.ireland
  }

  module {
    source = "../../network/security-group"
  }

  variables {
    name        = "cache"
    description = "ElastiCache sandbox test"
    vpc_id      = run.setup_vpc_ireland.id
    ingress     = { vpc = { cidr_ipv4 = "10.93.0.0/16", from_port = 6379 } }
  }
}

run "one_node" {
  state_key = "small"

  variables {
    replicas           = 0
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
  }

  assert {
    condition     = output.arn == "arn:aws:elasticache:us-east-1:${split(":", run.setup_vpc.arn)[4]}:replicationgroup:ecc-sbx-dev-it" && aws_elasticache_replication_group.this[0].member_clusters == toset(["ecc-sbx-dev-it-001"])
    error_message = "The node must have the name that the alarms use. Got ${jsonencode(aws_elasticache_replication_group.this[0].member_clusters)}."
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].transit_encryption_mode == "required" && aws_elasticache_replication_group.this[0].at_rest_encryption_enabled == "true"
    error_message = "AWS must encrypt the cache."
  }
}

run "changes_in_place" {
  state_key = "small"

  variables {
    engine_version     = "9.1"
    replicas           = 1
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    parameters         = { maxmemory-policy = "allkeys-lru" }
  }

  assert {
    condition     = output.endpoint == run.one_node.endpoint && startswith(aws_elasticache_replication_group.this[0].engine_version_actual, "9.1")
    error_message = "AWS must change the version, the nodes and the parameters in place. Got ${aws_elasticache_replication_group.this[0].engine_version_actual}."
  }
}

run "logs_on" {
  state_key = "small"

  variables {
    engine_version     = "9.1"
    replicas           = 1
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    parameters         = { maxmemory-policy = "allkeys-lru" }
    logs               = { create = true }
    alarms             = { create = true, thresholds = { denied_commands = 0, connections = 100, evictions = 0, denied_keys = 0 } }
  }

  assert {
    condition     = output.endpoint == run.one_node.endpoint && length(aws_elasticache_replication_group.this[0].log_delivery_configuration) == 2 && length(output.alarm_arns) == 18
    error_message = "AWS must take both logs and the alarms in place."
  }
}

run "refuses_another_port" {
  command   = plan
  state_key = "small"

  variables {
    engine_version     = "9.1"
    replicas           = 1
    port               = 7000
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
  }

  expect_failures = [aws_elasticache_replication_group.this]
}

run "back_again" {
  state_key = "small"

  variables {
    engine_version     = "9.1"
    replicas           = 0
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
  }

  assert {
    condition     = output.endpoint == run.one_node.endpoint && length(output.alarm_arns) == 0 && length(aws_elasticache_replication_group.this[0].member_clusters) == 1
    error_message = "Going back must keep the cache."
  }
}

run "sharded" {
  state_key = "sharded"

  variables {
    replicas           = 1
    name               = "shards"
    engine_version     = "9.1"
    node_type          = "cache.m7g.large"
    cluster_mode       = "enabled"
    durability         = "async"
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].durability == "async" && aws_elasticache_replication_group.this[0].member_clusters == toset(["ecc-sbx-dev-shards-0001-001", "ecc-sbx-dev-shards-0001-002"])
    error_message = "AWS must make one shard with a replica."
  }
}

run "sharded_scaling" {
  state_key = "sharded"

  variables {
    replicas           = 1
    name               = "shards"
    engine_version     = "9.1"
    node_type          = "cache.m7g.large"
    cluster_mode       = "enabled"
    durability         = "async"
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]

    auto_scaling = {
      shards = {
        min                         = 1
        max                         = 2
        wait_after_adding_seconds   = 300
        wait_after_removing_seconds = 1800
        schedules                   = { sale = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 1, max = 2, start = "2035-01-01T00:00:00Z", end = "2035-02-01T00:00:00Z" } }
      }

      replicas = {
        min                         = 1
        max                         = 2
        wait_after_adding_seconds   = 0
        wait_after_removing_seconds = 86400
        schedules                   = { later = { expression = "rate(1 day)", min = 1, max = 2, start = "2035-01-01T00:00:00Z" } }
      }
    }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].num_node_groups == 1 && length(aws_appautoscaling_policy.this) == 2
    error_message = "AWS must accept the auto scaling and keep the number of shards."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 300 && aws_appautoscaling_policy.this["shards"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 1800 && aws_appautoscaling_policy.this["replicas"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 86400
    error_message = "AWS must keep the waiting times."
  }

  assert {
    condition     = startswith(aws_appautoscaling_scheduled_action.this["replicas/later"].arn, "arn:") && aws_appautoscaling_scheduled_action.this["shards/sale"].start_time == "2035-01-01T00:00:00Z" && aws_appautoscaling_scheduled_action.this["shards/sale"].end_time == "2035-02-01T00:00:00Z"
    error_message = "AWS must accept the schedules and return their dates in UTC."
  }
}

run "sharded_scaling_no_change" {
  command   = plan
  state_key = "sharded"

  variables {
    replicas           = 1
    name               = "shards"
    engine_version     = "9.1"
    node_type          = "cache.m7g.large"
    cluster_mode       = "enabled"
    durability         = "async"
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]

    auto_scaling = {
      shards = {
        min                         = 1
        max                         = 2
        wait_after_adding_seconds   = 300
        wait_after_removing_seconds = 1800
        schedules                   = { sale = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 1, max = 2, start = "2035-01-01T00:00:00Z", end = "2035-02-01T00:00:00Z" } }
      }

      replicas = {
        min                         = 1
        max                         = 2
        wait_after_adding_seconds   = 0
        wait_after_removing_seconds = 86400
        schedules                   = { later = { expression = "rate(1 day)", min = 1, max = 2, start = "2035-01-01T00:00:00Z" } }
      }
    }
  }

  assert {
    condition     = output.arn == run.sharded.arn && length(aws_appautoscaling_scheduled_action.this) == 2
    error_message = "A second plan must keep the cache, its scaling and its schedules."
  }
}

run "redis" {
  state_key = "redis"

  variables {
    name               = "redis"
    engine             = "redis"
    engine_version     = "7.1"
    replicas           = 0
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
  }

  assert {
    condition     = length(aws_elasticache_user_group.this[0].user_ids) == 2
    error_message = "AWS must accept the locked default user."
  }
}

run "memcached" {
  state_key = "memcached"

  variables {
    memcached          = { nodes = 2 }
    name               = "memcached"
    engine             = "memcached"
    engine_version     = "1.6.22"
    encryption         = "off"
    final_snapshot     = null
    users              = {}
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
  }

  assert {
    condition     = length(distinct(aws_elasticache_cluster.this[0].cache_nodes[*].availability_zone)) == 2 && aws_elasticache_cluster.this[0].transit_encryption_enabled
    error_message = "AWS must make two nodes in two zones with TLS."
  }
}

run "global_first" {
  state_key = "global-first"

  variables {
    name               = "global"
    node_type          = "cache.m7g.large"
    replicas           = 0
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    global             = { create = true }
  }

  assert {
    condition     = endswith(output.global_id, "-ecc-sbx-dev-global")
    error_message = "AWS must make the global datastore. Got ${output.global_id}."
  }
}

run "global_second" {
  state_key = "global-second"

  providers = {
    aws = aws.ireland
  }

  variables {
    name               = "global"
    engine_version     = null
    node_type          = null
    replicas           = 0
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc_ireland.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group_ireland.id]
    global             = { id = run.global_first.global_id }
  }

  assert {
    condition     = aws_elasticache_replication_group.this[0].node_type == "cache.m7g.large" && aws_elasticache_replication_group.this[0].engine_version == "8.2"
    error_message = "The second cluster must take over the size and version of the first."
  }
}
