variables {
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine_version     = "9"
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

  mock_resource "aws_elasticache_serverless_cache" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws:elasticache:us-east-1:111122223333:serverlesscache:shop-prod-orders"
      endpoint        = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6379 }]
      reader_endpoint = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6380 }]
    }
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

  mock_resource "aws_elasticache_serverless_cache" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws-cn:elasticache:cn-north-1:111122223333:serverlesscache:shop-prod-orders"
      endpoint        = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6379 }]
      reader_endpoint = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6380 }]
    }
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

  mock_resource "aws_elasticache_serverless_cache" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws:elasticache:us-east-1:111122223333:serverlesscache:shop-prod-orders"
      endpoint        = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6379 }]
      reader_endpoint = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6380 }]
    }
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
    condition     = aws_elasticache_serverless_cache.this[0].name == "shop-prod-orders" && aws_elasticache_serverless_cache.this[0].engine == "valkey" && aws_elasticache_serverless_cache.this[0].major_engine_version == "9" && aws_elasticache_serverless_cache.this[0].description == "Cache shop-prod-orders"
    error_message = "The cache must run Valkey 9 with the full name."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].connection_type == "vpc" && aws_elasticache_serverless_cache.this[0].network_type == "ipv4" && length(aws_elasticache_serverless_cache.this[0].subnet_ids) == 3 && aws_elasticache_serverless_cache.this[0].security_group_ids == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The cache must be private, in all subnets and with the group of the caller."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The cache must use the key of the caller."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].snapshot_retention_limit == 1 && length(aws_elasticache_serverless_cache.this[0].cache_usage_limits) == 0 && aws_elasticache_serverless_cache.this[0].snapshot_arns_to_restore == null
    error_message = "One day of backups, no limits and no restore by default."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" })
    error_message = "The cache must have the governance tags."
  }

  assert {
    condition     = aws_elasticache_user.this["app"].user_id == "shop-prod-orders-app" && aws_elasticache_user.this["app"].user_name == "shop-prod-orders-app" && aws_elasticache_user.this["app"].engine == "valkey" && aws_elasticache_user.this["app"].access_string == "on ~* +@all" && aws_elasticache_user.this["app"].authentication_mode[0].type == "iam" && aws_elasticache_user.this["app"].passwords_wo_version == null
    error_message = "A user logs in with IAM, and its name is its ID."
  }

  assert {
    condition     = aws_elasticache_user_group.this[0].user_group_id == "shop-prod-orders" && aws_elasticache_user_group.this[0].engine == "valkey" && aws_elasticache_user_group.this[0].user_ids == toset(["shop-prod-orders-app"]) && length(aws_elasticache_user.default) == 0 && aws_elasticache_serverless_cache.this[0].user_group_id == "shop-prod-orders"
    error_message = "Only the users of the caller may be in the group, and the cache must use it."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:elasticache:us-east-1:111122223333:serverlesscache:shop-prod-orders" && output.endpoint == "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com" && output.reader_endpoint == output.endpoint && output.port == 6379 && output.reader_port == 6380
    error_message = "The outputs must name the cache, its address and both ports."
  }

  assert {
    condition     = output.user_names == tomap({ app = "shop-prod-orders-app" }) && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "The user name is an output, and there is no alarm and no alert."
  }

  assert {
    condition = jsondecode(output.connect_policy_json["app"]) == {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ConnectToCache"
        Effect   = "Allow"
        Action   = ["elasticache:Connect"]
        Resource = ["arn:aws:elasticache:us-east-1:111122223333:serverlesscache:shop-prod-orders", "arn:aws:elasticache:us-east-1:111122223333:user:mocked"]
      }]
    }
    error_message = "The policy must log in at this cache and as this user only."
  }
}

run "nulls" {
  command   = apply
  state_key = "nulls"

  variables {
    cluster_name          = null
    tags                  = null
    description           = null
    engine                = null
    encryption            = null
    public_access         = null
    network_type          = null
    user_group_id         = null
    usage_limits          = null
    backup_retention_days = null
    backup_window         = null
    restore               = null
    alarms                = null
    alerts                = null
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].name == "shop-prod-orders" && aws_elasticache_serverless_cache.this[0].engine == "valkey" && aws_elasticache_serverless_cache.this[0].connection_type == "vpc" && aws_elasticache_serverless_cache.this[0].snapshot_retention_limit == 1 && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    users        = { app = { access_string = "on ~* +@all", password = null }, reports = { access_string = "on ~* -@all +@read", password = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf", secret_version_id = null, password_version = null } } }
    usage_limits = { storage_gb = { min = null, max = 10 }, ecpu_per_second = null }
    alarms       = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts       = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_elasticache_user.this["reports"].passwords_wo_version == 1 && aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].data_storage[0].maximum == 10 && length(aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].ecpu_per_second) == 0 && aws_cloudwatch_event_rule.alert["ops"].state == "ENABLED" && length(output.alarm_arns) == 0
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
    condition     = aws_elasticache_serverless_cache.this[0].name == "a234567890123456789012345678901234567890" && aws_elasticache_serverless_cache.this[0].description == "Cache of the orders app" && aws_elasticache_serverless_cache.this[0].tags["Team"] == "orders" && aws_elasticache_serverless_cache.this[0].tags["Name"] == "shop-prod-orders-of-all-shops-in-every-country"
    error_message = "cluster_name with 40 characters must be the name, and the tag keeps the full name."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].user_group_id == "company-readers" && length(aws_elasticache_user.this) == 0 && length(aws_elasticache_user_group.this) == 0 && length(output.user_names) == 0 && length(output.connect_policy_json) == 0
    error_message = "With a group of the caller the module makes no user and no group."
  }
}

run "redis" {
  command   = apply
  state_key = "redis"

  variables {
    engine         = "redis"
    engine_version = "7"
    cluster_name   = "a2345678901234567890123456789012"
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].engine == "redis" && aws_elasticache_serverless_cache.this[0].major_engine_version == "7" && aws_elasticache_user_group.this[0].engine == "redis" && aws_elasticache_user.this["app"].engine == "redis"
    error_message = "Redis OSS needs a user group for Redis OSS."
  }

  assert {
    condition     = aws_elasticache_user.default[0].user_name == "default" && aws_elasticache_user.default[0].user_id == "a2345678901234567890123456789012-default" && aws_elasticache_user.default[0].access_string == "off ~keys* -@all +get" && aws_elasticache_user.default[0].no_password_required && aws_elasticache_user_group.this[0].user_ids == toset(["a2345678901234567890123456789012-app", "a2345678901234567890123456789012-default"])
    error_message = "The group must have a default user that is off."
  }
}

run "memcached" {
  command   = apply
  state_key = "memcached"

  variables {
    engine         = "memcached"
    engine_version = "1.6"
    users          = {}
    alarms         = { create = true, thresholds = { hit_rate = 50 } }
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].engine == "memcached" && aws_elasticache_serverless_cache.this[0].major_engine_version == "1.6" && aws_elasticache_serverless_cache.this[0].user_group_id == null && aws_elasticache_serverless_cache.this[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && length(aws_elasticache_user_group.this) == 0
    error_message = "Memcached has no users, and is encrypted with the key."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].snapshot_retention_limit == 1 && output.port == 11211 && output.reader_port == 11212
    error_message = "Memcached has other ports, and a backup each day too."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["hit_rate", "throttled"]) && local.alarms["hit_rate"].metric_queries["hits"].metric_name == "GetHits" && local.alarms["hit_rate"].metric_queries["misses"].metric_name == "GetMisses"
    error_message = "Memcached has no alarms about users, and other names for hits."
  }
}

run "memcached_backup" {
  command   = apply
  state_key = "memcached_backup"

  variables {
    engine                = "memcached"
    engine_version        = "1.6"
    users                 = {}
    backup_retention_days = 35
    backup_window         = "23:59"
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].snapshot_retention_limit == 35 && aws_elasticache_serverless_cache.this[0].daily_snapshot_time == "23:59"
    error_message = "Memcached backups are possible."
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
    condition     = aws_elasticache_user.this["reports"].passwords_wo_version == 3 && aws_elasticache_user.this["reports"].engine == "valkey" && aws_elasticache_user.this["app"].passwords_wo_version == null && keys(local.password_users) == ["reports"]
    error_message = "Only this user has a password, sent as version 3."
  }

  assert {
    condition     = toset(keys(output.connect_policy_json)) == toset(["app"]) && toset(keys(output.user_names)) == toset(["app", "reports"])
    error_message = "A user with a password needs no IAM policy."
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

run "public" {
  command   = apply
  state_key = "public"

  variables {
    public_access      = true
    subnet_ids         = []
    security_group_ids = []
    network_type       = "dual_stack"
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].connection_type == "public" && aws_elasticache_serverless_cache.this[0].network_type == "dual_stack" && aws_elasticache_serverless_cache.this[0].user_group_id == "shop-prod-orders"
    error_message = "A public cache has an address on the internet and still needs the login."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    subnet_ids  = ["subnet-0a1b2c3d", "subnet-0a1b2c3e"]
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].kms_key_id == null && length(data.aws_kms_key.this) == 0 && length(aws_elasticache_serverless_cache.this[0].subnet_ids) == 2
    error_message = "With the key of AWS no key is sent or checked."
  }
}

run "oldest_valkey" {
  command   = apply
  state_key = "oldest_valkey"

  variables {
    engine_version = "7"
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].major_engine_version == "7"
    error_message = "Valkey 7 works."
  }
}

run "newer_valkey" {
  command   = apply
  state_key = "newer_valkey"

  variables {
    engine_version     = "10"
    public_access      = true
    subnet_ids         = []
    security_group_ids = []
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].major_engine_version == "10"
    error_message = "A later major version works, also for a public cache."
  }
}

run "lowest_limits" {
  command   = apply
  state_key = "lowest_limits"

  variables {
    usage_limits          = { storage_gb = { min = 1, max = 1 }, ecpu_per_second = { min = 1000, max = 1000 } }
    backup_retention_days = 0
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].data_storage[0].minimum == 1 && aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].data_storage[0].maximum == 1 && aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].data_storage[0].unit == "GB" && aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].ecpu_per_second[0].minimum == 1000 && aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].ecpu_per_second[0].maximum == 1000 && aws_elasticache_serverless_cache.this[0].snapshot_retention_limit == 0
    error_message = "The lowest limits work, and 0 turns the backups off."
  }
}

run "highest_limits" {
  command   = apply
  state_key = "highest_limits"

  variables {
    usage_limits = { storage_gb = { max = 5000 }, ecpu_per_second = { min = 15000000 } }
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].data_storage[0].maximum == 5000 && aws_elasticache_serverless_cache.this[0].cache_usage_limits[0].ecpu_per_second[0].minimum == 15000000
    error_message = "The highest limits work."
  }
}

run "restore" {
  command   = apply
  state_key = "restore"

  variables {
    restore = { snapshot_arns = ["arn:aws:elasticache:us-east-1:111122223333:serverlesscachesnapshot:shop-prod-orders-old", "arn:aws:elasticache:us-east-1:111122223333:snapshot:automatic.shop-2026-12-01-03-00", "arn:aws:s3:::shop-backups/orders.rdb"] }
  }

  assert {
    condition     = length(aws_elasticache_serverless_cache.this[0].snapshot_arns_to_restore) == 3
    error_message = "The new cache must be filled from the backups."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    tags                  = { Team = "orders" }
    usage_limits          = { storage_gb = { max = 100 }, ecpu_per_second = { max = 10000 } }
    backup_retention_days = 7
    backup_window         = "03:00"

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      disabled      = ["iam_throttled"]
      thresholds    = { connections = 500, evictions = 0, hit_rate = 60, read_latency = 1000, write_latency = 2000, throttled = 5 }
    }

    alerts = {
      ops     = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" }
      changes = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = ["changed"], enabled = false }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["login_failures", "denied_commands", "connections", "ecpu", "evictions", "hit_rate", "denied_keys", "read_latency", "storage", "throttled", "write_latency"])
    error_message = "All alarms must exist, except the disabled one."
  }

  assert {
    condition = {
      for key, alarm in local.alarms : key => [alarm.metric_name, alarm.statistic, alarm.threshold] if key != "hit_rate"
      } == {
      login_failures  = ["AuthenticationFailures", "Sum", 0]
      denied_commands = ["CommandAuthorizationFailures", "Sum", 0]
      connections     = ["CurrConnections", "Maximum", 500]
      ecpu            = ["ElastiCacheProcessingUnits", "Sum", 450000]
      evictions       = ["Evictions", "Sum", 0]
      denied_keys     = ["KeyAuthorizationFailures", "Sum", 0]
      read_latency    = ["SuccessfulReadRequestLatency", "Average", 1000]
      storage         = ["BytesUsedForCache", "Maximum", 75000000000]
      throttled       = ["ThrottledCmds", "Sum", 5]
      write_latency   = ["SuccessfulWriteRequestLatency", "Average", 2000]
    }
    error_message = "Each alarm needs its metric, and storage and ecpu 75 percent of the limit."
  }

  assert {
    condition     = alltrue([for key, alarm in local.alarms : alarm.dimensions == { clusterId = "shop-prod-orders" } && alarm.namespace == "AWS/ElastiCache" && alarm.period == 60 && alarm.datapoints_to_alarm == 3 && alarm.evaluation_periods == 5 && alarm.comparison_operator == "GreaterThanThreshold" if key != "hit_rate"])
    error_message = "The alarms must watch this cache."
  }

  assert {
    condition     = local.alarms["hit_rate"].comparison_operator == "LessThanThreshold" && local.alarms["hit_rate"].threshold == 60 && local.alarms["hit_rate"].metric_queries["hits"].metric_name == "CacheHits" && local.alarms["hit_rate"].metric_queries["hit_rate"].expression == "100 * hits / (hits + misses)"
    error_message = "The hit rate must be counted from hits and misses."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["ops"].name == "shop-prod-orders-elasticache-ops" && aws_cloudwatch_event_rule.alert["ops"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["changes"].state == "DISABLED" && aws_cloudwatch_event_target.alert["ops"].arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" && aws_cloudwatch_event_target.alert["ops"].rule == "shop-prod-orders-elasticache-ops"
    error_message = "Each alert needs its rule and target."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern) == {
      source    = ["aws.elasticache"]
      resources = ["arn:aws:elasticache:us-east-1:111122223333:serverlesscache:shop-prod-orders"]
      "detail-type" = [
        { "equals-ignore-case" = "Cache deleted" },
        { "equals-ignore-case" = "Cache creation failed" },
        { "equals-ignore-case" = "Cache update failed" },
        { "equals-ignore-case" = "Cache updated failed" },
        { "equals-ignore-case" = "Cache limit approaching" },
        { "equals-ignore-case" = "Snapshot creation failed" },
      ]
    }
    error_message = "The default events of this cache only."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern)["detail-type"] == [{ "equals-ignore-case" = "Cache created" }, { "equals-ignore-case" = "Cache updated" }, { "equals-ignore-case" = "Snapshot created" }]
    error_message = "changed must match what was made or changed."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  assert {
    condition     = length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0 && length(aws_elasticache_serverless_cache.this[0].cache_usage_limits) == 0 && aws_elasticache_serverless_cache.this[0].name == "shop-prod-orders"
    error_message = "Without the options only the cache stays."
  }
}

run "alarms_by_default" {
  command   = apply
  state_key = "alarms_by_default"

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["login_failures", "denied_commands", "iam_throttled", "denied_keys", "throttled"])
    error_message = "Without limits and thresholds only these alarms exist."
  }
}

run "keep_first" {
  command   = apply
  state_key = "keep"

  assert {
    condition     = !terraform_data.created.output.memcached && !terraform_data.created.output.joined && terraform_data.created.output.region == "us-east-1" && terraform_data.created.output.type == "serverless"
    error_message = "The module must remember the engine, the Region and the type."
  }
}

run "keep_refuses_type" {
  command   = plan
  state_key = "keep"

  variables {
    type           = "cluster"
    engine_version = "9.1"
    node_type      = "cache.r7g.large"
  }

  expect_failures = [terraform_data.created]
}

run "keep_refuses_kms_key" {
  command   = plan
  state_key = "keep"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "keep_refuses_name" {
  command   = plan
  state_key = "keep"

  variables {
    name = "invoices"
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "keep_refuses_subnets" {
  command   = plan
  state_key = "keep"

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "keep_refuses_network" {
  command   = plan
  state_key = "keep"

  variables {
    network_type = "dual_stack"
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "keep_refuses_public" {
  command   = plan
  state_key = "keep"

  variables {
    public_access      = true
    subnet_ids         = []
    security_group_ids = []
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "keep_refuses_engine" {
  command   = plan
  state_key = "keep"

  variables {
    engine         = "memcached"
    engine_version = "1.6"
    users          = {}
  }

  expect_failures = [terraform_data.created]
}

run "keep_region_first" {
  command   = apply
  state_key = "keep-region"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = terraform_data.created.output.region == "us-east-1"
    error_message = "Start in one Region."
  }
}

run "keep_refuses_region" {
  command   = plan
  state_key = "keep-region"
  providers = {
    aws = aws.china
  }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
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

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "keep_afterwards" {
  command   = apply
  state_key = "keep"

  variables {
    subnet_ids         = ["subnet-0a1b2c3d4e5f60003", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60001"]
    security_group_ids = ["sg-0a1b2c3d4e5f60002"]
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].security_group_ids == toset(["sg-0a1b2c3d4e5f60002"])
    error_message = "A refused change must change nothing, and the order of the subnets does not count."
  }
}

run "upgrade_redis" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine         = "redis"
    engine_version = "7"
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].engine == "redis" && length(aws_elasticache_user.default) == 1
    error_message = "Start with Redis OSS."
  }
}

run "upgrade_to_valkey" {
  command   = apply
  state_key = "upgrade"

  variables {
    engine_version = "8"
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this[0].engine == "valkey" && aws_elasticache_serverless_cache.this[0].major_engine_version == "8" && aws_elasticache_user_group.this[0].engine == "valkey" && length(aws_elasticache_user.default) == 0 && aws_elasticache_user.this["app"].engine == "redis"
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
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    alerts      = { ops = { sns_topic_arn = "arn:aws-cn:sns:cn-north-1:111122223333:shop-prod-alerts" } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).resources == ["arn:aws-cn:elasticache:cn-north-1:111122223333:serverlesscache:shop-prod-orders"]
    error_message = "The ARN must use the partition and Region of the provider."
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

  expect_failures = [aws_elasticache_serverless_cache.this]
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

run "wrong_cluster_name_digit" {
  command = plan

  variables {
    application = "1shop"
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

run "wrong_version_valkey_minor" {
  command = plan

  variables {
    engine_version = "9.1"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_valkey_old" {
  command = plan

  variables {
    engine_version = "6"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_redis" {
  command = plan

  variables {
    engine         = "redis"
    engine_version = "6"
  }

  expect_failures = [var.engine_version]
}

run "wrong_version_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.5"
    users          = {}
  }

  expect_failures = [var.engine_version]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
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

run "wrong_public_old_version" {
  command = plan

  variables {
    public_access      = true
    engine_version     = "8"
    subnet_ids         = []
    security_group_ids = []
  }

  expect_failures = [var.public_access]
}

run "wrong_public_redis" {
  command = plan

  variables {
    public_access      = true
    engine             = "redis"
    engine_version     = "7"
    subnet_ids         = []
    security_group_ids = []
  }

  expect_failures = [var.public_access]
}

run "wrong_public_password" {
  command = plan

  variables {
    public_access      = true
    subnet_ids         = []
    security_group_ids = []
    users              = { app = { access_string = "on ~* +@all", password = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-reports-AbCdEf" } } }
  }

  expect_failures = [var.public_access]
}

run "wrong_public_subnets" {
  command = plan

  variables {
    public_access      = true
    security_group_ids = []
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_public_groups" {
  command = plan

  variables {
    public_access = true
    subnet_ids    = []
  }

  expect_failures = [var.security_group_ids]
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

run "wrong_subnet_four" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c31", "subnet-0a1b2c32", "subnet-0a1b2c33", "subnet-0a1b2c34"]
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
    engine_version = "1.6"
  }

  expect_failures = [var.users]
}

run "wrong_group_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6"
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
    engine_version = "7"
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

run "wrong_user_null_string" {
  command = plan

  variables {
    users = { app = { access_string = null } }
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

run "wrong_user_secret_null" {
  command = plan

  variables {
    users = { app = { access_string = "on ~* +@all", password = { secret_arn = null } } }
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

run "wrong_user_group_long" {
  command = plan

  variables {
    users         = {}
    user_group_id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.user_group_id]
}

run "wrong_limits_empty" {
  command = plan

  variables {
    usage_limits = {}
  }

  expect_failures = [var.usage_limits]
}

run "wrong_limits_empty_storage" {
  command = plan

  variables {
    usage_limits = { storage_gb = {} }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_storage_low" {
  command = plan

  variables {
    usage_limits = { storage_gb = { max = 0 } }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_storage_high" {
  command = plan

  variables {
    usage_limits = { storage_gb = { max = 5001 } }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_storage_decimal" {
  command = plan

  variables {
    usage_limits = { storage_gb = { max = 1.5 } }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_ecpu_low" {
  command = plan

  variables {
    usage_limits = { ecpu_per_second = { min = 999 } }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_ecpu_high" {
  command = plan

  variables {
    usage_limits = { ecpu_per_second = { max = 15000001 } }
  }

  expect_failures = [var.usage_limits]
}

run "wrong_limits_min_over_max" {
  command = plan

  variables {
    usage_limits = { storage_gb = { min = 10, max = 5 } }
  }

  expect_failures = [var.usage_limits]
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

run "wrong_retention_decimal" {
  command = plan

  variables {
    backup_retention_days = 1.5
  }

  expect_failures = [var.backup_retention_days]
}

run "wrong_backup_window" {
  command = plan

  variables {
    backup_window = "03:00-04:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_backup_window_without_backup" {
  command = plan

  variables {
    backup_window         = "03:00"
    backup_retention_days = 0
  }

  expect_failures = [var.backup_window]
}

run "wrong_restore_empty" {
  command = plan

  variables {
    restore = { snapshot_arns = [] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_name" {
  command = plan

  variables {
    restore = { snapshot_arns = ["shop-prod-orders-old"] }
  }

  expect_failures = [var.restore]
}

run "wrong_restore_null" {
  command = plan

  variables {
    restore = { snapshot_arns = null }
  }

  expect_failures = [var.restore]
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

run "wrong_alarm_disabled_key" {
  command = plan

  variables {
    alarms = { disabled = ["disk"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_memcached_key" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6"
    users          = {}
    alarms         = { disabled = ["denied_keys"] }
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
    alarms = { thresholds = { hit_rate = 101 } }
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

run "wrong_alert_label" {
  command = plan

  variables {
    alerts = { Ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_long" {
  command = plan

  variables {
    alerts = { "a-label-that-makes-the-name-too-long" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_null" {
  command = plan

  variables {
    alerts = { ops = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_fifo" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = ["failover"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_no_event" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "type_is_serverless" {
  command   = apply
  state_key = "type"

  assert {
    condition     = length(aws_elasticache_serverless_cache.this) == 1 && length(aws_elasticache_replication_group.this) + length(aws_elasticache_cluster.this) + length(aws_elasticache_subnet_group.this) + length(aws_elasticache_parameter_group.this) + length(aws_elasticache_global_replication_group.this) + length(aws_appautoscaling_target.this) + length(module.log_group) == 0
    error_message = "Without type the module makes only a serverless cache, and nothing of a cluster."
  }

  assert {
    condition     = output.reader_port == 6380 && output.global_id == null
    error_message = "Outputs of a cluster must be null."
  }
}

run "wrong_type_unknown" {
  command = plan

  variables {
    type = "nodes"
  }

  expect_failures = [var.type]
}

run "wrong_type_node_type" {
  command = plan

  variables {
    node_type = "cache.r7g.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_type_cluster_mode" {
  command = plan

  variables {
    cluster_mode = "enabled"
  }

  expect_failures = [var.cluster_mode]
}

run "wrong_type_replicas" {
  command = plan

  variables {
    replicas = 1
  }

  expect_failures = [var.replicas]
}

run "wrong_type_shards" {
  command = plan

  variables {
    shards = 2
  }

  expect_failures = [var.shards]
}

run "wrong_type_memcached" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6"
    users          = {}
    memcached      = { nodes = 2 }
  }

  expect_failures = [var.memcached]
}

run "wrong_type_port" {
  command = plan

  variables {
    port = 7000
  }

  expect_failures = [var.port]
}

run "wrong_type_parameters" {
  command = plan

  variables {
    parameters = { maxmemory-policy = "noeviction" }
  }

  expect_failures = [var.parameters]
}

run "wrong_type_durability" {
  command = plan

  variables {
    durability = "disabled"
  }

  expect_failures = [var.durability]
}

run "wrong_type_auto_scaling" {
  command = plan

  variables {
    auto_scaling = { shards = { min = 1, max = 2 } }
  }

  expect_failures = [var.auto_scaling]
}

run "wrong_type_global" {
  command = plan

  variables {
    global = { create = true }
  }

  expect_failures = [var.global]
}

run "wrong_type_final_snapshot" {
  command = plan

  variables {
    final_snapshot = true
  }

  expect_failures = [var.final_snapshot]
}

run "wrong_type_maintenance_window" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-sun:04:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_type_apply_immediately" {
  command = plan

  variables {
    apply_immediately = true
  }

  expect_failures = [var.apply_immediately]
}

run "wrong_type_logs" {
  command = plan

  variables {
    logs = { create = true }
  }

  expect_failures = [var.logs]
}

run "wrong_type_notification_topic" {
  command = plan

  variables {
    notification_topic_arn = "arn:aws:sns:us-east-1:111122223333:cache"
  }

  expect_failures = [var.notification_topic_arn]
}

run "wrong_type_restore" {
  command = plan

  variables {
    restore = { snapshot_name = "old" }
  }

  expect_failures = [var.restore]
}

run "wrong_type_backup_window" {
  command = plan

  variables {
    backup_window = "03:00-04:00"
  }

  expect_failures = [var.backup_window]
}

run "wrong_type_version_missing" {
  command = plan

  variables {
    engine_version = null
  }

  expect_failures = [var.engine_version]
}

run "wrong_type_encryption_off" {
  command = plan

  variables {
    engine         = "memcached"
    engine_version = "1.6"
    users          = {}
    encryption     = "off"
    kms_key_arn    = null
  }

  expect_failures = [var.encryption]
}

run "wrong_type_alarm_of_nodes" {
  command = plan

  variables {
    alarms = { thresholds = { engine_cpu = 50 } }
  }

  expect_failures = [var.alarms]
}
