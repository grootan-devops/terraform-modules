provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "oregon"
  region = "us-west-2"
}

variables {
  application    = "mdb-sbx"
  environment    = "dev"
  name           = "it"
  engine_version = "7.3"
  node_type      = "db.t4g.small"
  users          = { app = { access_string = "on ~orders:* resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info" } }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    name       = "vpc"
    cidr_block = "10.91.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { cache = { type = "isolated", cidr_blocks = { us-east-1a = "10.91.0.0/24", us-east-1b = "10.91.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../network/security-group"
  }

  variables {
    name        = "cache"
    description = "MemoryDB sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.91.0.0/16", from_port = 6379 } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "key"
    deletion_window_in_days = 7
  }
}

run "cluster" {
  variables {
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    kms_key_arn           = run.setup_kms.arn
    backup_retention_days = 1
  }

  assert {
    condition     = can(regex("^clustercfg\\.mdb-sbx-dev-it\\.[a-z0-9]+\\.memorydb\\.us-east-1\\.amazonaws\\.com$", output.endpoint)) && output.port == 6379
    error_message = "The endpoint must have the form of the AWS docs. Got ${output.endpoint}."
  }

  assert {
    condition     = length(flatten([for shard in aws_memorydb_cluster.this[0].shards : shard.nodes])) == 1 && aws_memorydb_cluster.this[0].kms_key_arn == run.setup_kms.arn
    error_message = "AWS must make one node and use the key."
  }

  assert {
    condition     = aws_memorydb_user.this["app"].access_string == var.users["app"].access_string
    error_message = "AWS must return the access string as it was sent, or every plan shows a change. Got ${aws_memorydb_user.this["app"].access_string}."
  }
}

run "no_change" {
  command = plan

  variables {
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    kms_key_arn           = run.setup_kms.arn
    backup_retention_days = 1
  }

  assert {
    condition     = output.arn == run.cluster.arn && output.endpoint == run.cluster.endpoint
    error_message = "A second plan must keep the cluster."
  }
}

run "changes_in_place" {
  variables {
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    kms_key_arn           = run.setup_kms.arn
    backup_retention_days = 2
    replicas              = 1
    backup_window         = "01:00-02:00"
    maintenance_window    = "sun:03:00-sun:04:00"
    parameters            = { maxmemory-policy = "allkeys-lru" }
    alarms                = { create = true, thresholds = { connections = 100, evictions = 10 } }
  }

  assert {
    condition     = output.arn == run.cluster.arn && aws_memorydb_cluster.this[0].parameter_group_name == "mdb-sbx-dev-it-valkey7" && length(output.alarm_arns) == 11
    error_message = "AWS must accept the parameters and every alarm without a new cluster."
  }

  assert {
    condition     = length(distinct(flatten([for shard in aws_memorydb_cluster.this[0].shards : [for node in shard.nodes : node.availability_zone]]))) == 2
    error_message = "AWS must put the replica into another zone."
  }
}

run "back_again" {
  variables {
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    kms_key_arn           = run.setup_kms.arn
    backup_retention_days = 0
    final_snapshot        = false
  }

  assert {
    condition     = output.arn == run.cluster.arn && aws_memorydb_cluster.this[0].parameter_group_name == "default.memorydb-valkey7" && length(output.alarm_arns) == 0
    error_message = "Going back must keep the cluster and remove the parameters and alarms."
  }
}

run "setup_vpc_oregon" {
  state_key = "vpc-oregon"

  providers = {
    aws = aws.oregon
  }

  module {
    source = "../../network/vpc"
  }

  variables {
    name       = "vpc-oregon"
    cidr_block = "10.92.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { cache = { type = "isolated", cidr_blocks = { us-west-2a = "10.92.0.0/24" } } }
  }
}

run "setup_security_group_oregon" {
  state_key = "security-group-oregon"

  providers = {
    aws = aws.oregon
  }

  module {
    source = "../../network/security-group"
  }

  variables {
    name        = "cache-oregon"
    description = "MemoryDB sandbox test"
    vpc_id      = run.setup_vpc_oregon.id
    ingress     = { vpc = { cidr_ipv4 = "10.92.0.0/16", from_port = 6379 } }
  }
}

run "first_region" {
  state_key = "first"

  variables {
    name                  = "global"
    node_type             = "db.r7g.xlarge"
    replicas              = 0
    encryption            = "aws_key"
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    backup_retention_days = 0
    final_snapshot        = false
    global                = { create = true }
    alarms                = { create = true }
  }

  assert {
    condition     = endswith(output.global_id, "-mdb-sbx-dev-global") && contains(keys(output.alarm_arns), "global_lag")
    error_message = "AWS must put letters in front of the name. Got ${output.global_id}."
  }
}

run "second_region" {
  state_key = "second"

  providers = {
    aws = aws.oregon
  }

  variables {
    name                  = "global"
    node_type             = "db.r7g.xlarge"
    replicas              = 0
    encryption            = "aws_key"
    subnet_ids            = run.setup_vpc_oregon.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group_oregon.id]
    backup_retention_days = 0
    final_snapshot        = false
    global                = { id = run.first_region.global_id }
  }

  assert {
    condition     = split(":", output.arn)[3] == "us-west-2" && output.global_id == run.first_region.global_id
    error_message = "The second Region must join the same multi-Region cluster."
  }
}

run "more_shards_in_all_regions" {
  state_key = "first"

  variables {
    name                  = "global"
    node_type             = "db.r7g.xlarge"
    shards                = 2
    replicas              = 0
    encryption            = "aws_key"
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    backup_retention_days = 0
    final_snapshot        = false
    global                = { create = true }
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this[0].num_shards == 2
    error_message = "The first call must change the shards of all Regions."
  }
}

run "second_region_follows" {
  command   = plan
  state_key = "second"

  providers = {
    aws = aws.oregon
  }

  variables {
    name                  = "global"
    node_type             = "db.r7g.xlarge"
    shards                = 2
    replicas              = 0
    encryption            = "aws_key"
    subnet_ids            = run.setup_vpc_oregon.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group_oregon.id]
    backup_retention_days = 0
    final_snapshot        = false
    global                = { id = run.first_region.global_id }
  }

  assert {
    condition     = aws_memorydb_cluster.member[0].num_shards == 2
    error_message = "The second Region must have the new shards without a change of its own."
  }
}
