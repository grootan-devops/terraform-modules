provider "aws" {
  region = "us-east-1"
}

variables {
  application    = "ecs-sbx"
  environment    = "dev"
  name           = "it"
  engine_version = "8"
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
    description = "ElastiCache sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.91.0.0/16", from_port = 6379, to_port = 6380 } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "cache"
    deletion_window_in_days = 7
  }
}

run "valkey" {
  state_key = "valkey"

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    users = {
      app    = { access_string = "on ~* +@all" }
      reader = { access_string = "on ~orders:* -@all +@read +@connection" }
    }
  }

  assert {
    condition     = output.arn == "arn:aws:elasticache:us-east-1:${split(":", run.setup_vpc.arn)[4]}:serverlesscache:ecs-sbx-dev-it" && output.arn == local.cache_arn
    error_message = "The ARN must have the form that the alerts use. Got ${output.arn}."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].endpoint[0].port == output.port && aws_elasticache_serverless_cache.this[0].reader_endpoint[0].port == output.reader_port
    error_message = "AWS must use the ports of the outputs."
  }

  assert {
    condition     = aws_elasticache_user.this["reader"].access_string == "on ~orders:* -@all +@read +@connection"
    error_message = "AWS must keep the access string as it is. Got ${aws_elasticache_user.this["reader"].access_string}."
  }
}

run "valkey_changes" {
  state_key = "valkey"

  variables {
    engine_version        = "9"
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    kms_key_arn           = run.setup_kms.arn
    users                 = { app = { access_string = "on ~* +@all" } }
    usage_limits          = { storage_gb = { max = 2 }, ecpu_per_second = { max = 2000 } }
    backup_retention_days = 2
    backup_window         = "03:00"
    alarms                = { create = true, thresholds = { connections = 100, evictions = 0, hit_rate = 50, read_latency = 1000, write_latency = 1000 } }
    alerts                = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:${split(":", run.setup_vpc.arn)[4]}:ecs-sbx-not-there" } }
  }

  assert {
    condition     = output.endpoint == run.valkey.endpoint && startswith(aws_elasticache_serverless_cache.this[0].full_engine_version, "9") && length(output.alarm_arns) == 12
    error_message = "AWS must change everything in place. Got ${aws_elasticache_serverless_cache.this[0].full_engine_version}."
  }
}

run "valkey_without_limits" {
  state_key = "valkey"

  variables {
    engine_version     = "9"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    users              = { app = { access_string = "on ~* +@all" } }
  }

  assert {
    condition     = output.endpoint == run.valkey.endpoint && length(output.alarm_arns) == 0
    error_message = "Going back must keep the cache."
  }
}

run "redis" {
  state_key = "redis"

  variables {
    name               = "redis"
    engine             = "redis"
    engine_version     = "7"
    encryption         = "aws_key"
    subnet_ids         = run.setup_vpc.subnet_ids["cache"]
    security_group_ids = [run.setup_security_group.id]
    users              = { app = { access_string = "on ~* +@all" } }
  }

  assert {
    condition     = aws_elasticache_user.default[0].access_string == "off ~keys* -@all +get" && length(aws_elasticache_user_group.this[0].user_ids) == 2
    error_message = "AWS must accept the locked default user."
  }
}

run "memcached" {
  state_key = "memcached"

  variables {
    name                  = "memcached"
    engine                = "memcached"
    engine_version        = "1.6"
    encryption            = "aws_key"
    subnet_ids            = run.setup_vpc.subnet_ids["cache"]
    security_group_ids    = [run.setup_security_group.id]
    backup_retention_days = 1
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].endpoint[0].port == 11211 && aws_elasticache_serverless_cache.this[0].snapshot_retention_limit == 1
    error_message = "AWS must make backups of Memcached."
  }
}

run "public" {
  state_key = "public"

  variables {
    name           = "public"
    engine_version = "9"
    encryption     = "aws_key"
    public_access  = true
    users          = { laptop = { access_string = "on ~* +@all" } }
    usage_limits   = { storage_gb = { max = 1 }, ecpu_per_second = { max = 1000 } }
  }

  assert {
    condition     = strcontains(output.endpoint, ".public.") && aws_elasticache_serverless_cache.this[0].connection_type == "public"
    error_message = "AWS must give the cache an address on the internet. Got ${output.endpoint}."
  }
}
