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

  mock_resource "aws_elasticache_serverless_cache" {
    defaults = {
      arn             = "arn:aws:elasticache:us-east-1:111122223333:serverlesscache:app-dev-cache"
      endpoint        = [{ address = "app-dev-cache.serverless.use1.cache.amazonaws.com", port = 6379 }]
      reader_endpoint = [{ address = "app-dev-cache.serverless.use1.cache.amazonaws.com", port = 6380 }]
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

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:app-dev-cache"
    }
  }
}

# The second subnet sits in another AZ.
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

run "valkey_defaults" {
  command = plan

  assert {
    condition     = aws_elasticache_serverless_cache.this.name == "app-dev-cache" && aws_elasticache_serverless_cache.this.engine == "valkey" && aws_elasticache_serverless_cache.this.major_engine_version == "8"
    error_message = "The default must be a Valkey 8 cache named app-dev-cache."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.kms_key_id == var.kms_key_arn && aws_elasticache_serverless_cache.this.connection_type == "vpc"
    error_message = "The cache must use the caller key and stay inside the VPC."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.snapshot_retention_limit == 7 && aws_elasticache_serverless_cache.this.snapshot_arns_to_restore == null
    error_message = "Daily snapshots must be kept 7 days and nothing restored by default."
  }

  assert {
    condition     = length(aws_elasticache_serverless_cache.this.cache_usage_limits) == 0
    error_message = "No usage limit may be set by default."
  }

  assert {
    condition     = toset(keys(aws_vpc_security_group_ingress_rule.this)) == toset(["sg-app-primary", "sg-app-reader"]) && aws_vpc_security_group_ingress_rule.this["sg-app-primary"].from_port == 6379 && aws_vpc_security_group_ingress_rule.this["sg-app-reader"].from_port == 6380
    error_message = "Both Valkey ports must be open to the listed group and nothing else."
  }

  assert {
    condition     = aws_elasticache_user.this["app"].authentication_mode[0].type == "iam" && aws_elasticache_user.this["app"].access_string == "on ~* -@all +@read"
    error_message = "Users must be IAM-authenticated and read-only by default."
  }

  assert {
    condition     = aws_elasticache_user.this["app"].user_id == aws_elasticache_user.this["app"].user_name
    error_message = "IAM authentication needs user_name equal to user_id."
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }
}

run "outputs" {
  command = apply

  assert {
    condition     = jsondecode(output.connect_policy_json).Statement[0].Action[0] == "elasticache:Connect" && length(jsondecode(output.connect_policy_json).Statement[0].Resource) == 2
    error_message = "The client policy must name the cache and the user only."
  }

  assert {
    condition     = output.port == 6379 && output.reader_port == 6380 && output.endpoint == "app-dev-cache.serverless.use1.cache.amazonaws.com"
    error_message = "Endpoint outputs must match the engine."
  }
}

run "memcached" {
  command = plan

  variables {
    engine = "memcached"
    access = null
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.engine == "memcached" && aws_elasticache_serverless_cache.this.major_engine_version == "1.6" && aws_elasticache_serverless_cache.this.user_group_id == null
    error_message = "Memcached must be 1.6 without a user group."
  }

  assert {
    condition     = length(aws_elasticache_user.this) == 0 && length(aws_elasticache_user_group.this) == 0 && output.connect_policy_json == null
    error_message = "Memcached must create no users."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["sg-app-primary"].from_port == 11211 && aws_vpc_security_group_ingress_rule.this["sg-app-reader"].from_port == 11212 && output.port == 11211 && output.reader_port == 11212
    error_message = "Both Memcached ports must be open."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.kms_key_id == var.kms_key_arn
    error_message = "Memcached must use the caller key."
  }
}

run "existing_user_group" {
  command = plan

  variables {
    access = { user_group_id = "shared-users" }
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.user_group_id == "shared-users" && length(aws_elasticache_user.this) == 0 && length(aws_elasticache_user_group.this) == 0 && output.connect_policy_json == null
    error_message = "The existing group must be attached and no user created."
  }
}

run "usage_limits" {
  command = plan

  variables {
    usage_limits = {
      data_storage_gb = { maximum = 10 }
      ecpu_per_second = { minimum = 2000, maximum = 5000 }
    }
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.cache_usage_limits[0].data_storage[0].maximum == 10 && aws_elasticache_serverless_cache.this.cache_usage_limits[0].data_storage[0].unit == "GB" && aws_elasticache_serverless_cache.this.cache_usage_limits[0].ecpu_per_second[0].minimum == 2000
    error_message = "Limits must reach the cache."
  }
}

run "single_usage_limit" {
  command = plan

  variables {
    usage_limits = { data_storage_gb = { maximum = 10 } }
  }

  assert {
    condition     = length(aws_elasticache_serverless_cache.this.cache_usage_limits[0].data_storage) == 1 && length(aws_elasticache_serverless_cache.this.cache_usage_limits[0].ecpu_per_second) == 0
    error_message = "An unset limit must be left out."
  }
}

run "cidr_ingress_and_extra_groups" {
  command = apply

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4             = { batch = "10.0.0.0/24" }
      additional_security_group_ids = ["sg-0bbbbbbbbbbbbbbbb"]
    }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["cidr-batch-primary"].cidr_ipv4 == "10.0.0.0/24" && aws_vpc_security_group_ingress_rule.this["cidr-batch-reader"].from_port == 6380 && length(aws_vpc_security_group_ingress_rule.this) == 2
    error_message = "CIDR rules must cover both ports."
  }

  assert {
    condition     = length(aws_elasticache_serverless_cache.this.security_group_ids) == 2
    error_message = "Additional groups must be attached."
  }
}

run "long_name_is_truncated" {
  command = plan

  variables {
    name = "a-very-long-component-name-for-the-cache"
  }

  assert {
    condition     = length(aws_elasticache_serverless_cache.this.name) <= 40 && startswith(aws_elasticache_serverless_cache.this.name, "app-dev-a-very-long-component-name") && !strcontains(aws_elasticache_serverless_cache.this.name, "--")
    error_message = "Long names must be hash-truncated to 40 characters."
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.tags["Name"] == "app-dev-a-very-long-component-name-for-the-cache"
    error_message = "The Name tag must keep the full name."
  }
}

run "mandatory_tags_win" {
  command = plan

  variables {
    tags = { ManagedBy = "x", Team = "x" }
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.tags["ManagedBy"] == "Terraform" && aws_elasticache_serverless_cache.this.tags["Team"] == "x"
    error_message = "Mandatory tags must win and caller tags be kept."
  }
}

run "alarms_without_limits" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["throttled_cmds"])
    error_message = "Without limits or thresholds only throttled_cmds may be created."
  }

  assert {
    condition     = local.alarms["throttled_cmds"].dimensions == { clusterId = "app-dev-cache" }
    error_message = "Serverless metrics use the clusterId dimension."
  }
}

run "alarms_from_limits" {
  command = plan

  variables {
    usage_limits = {
      data_storage_gb = { maximum = 10 }
      ecpu_per_second = { maximum = 1000 }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
      disabled      = ["throttled_cmds"]
      thresholds    = { evictions = 100 }
    }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["bytes_used", "ecpu", "evictions"])
    error_message = "Limits and thresholds must turn on alarms, and disabled must skip."
  }

  assert {
    condition     = local.alarms["bytes_used"].threshold == 8589934592 && local.alarms["ecpu"].threshold == 48000
    error_message = "Default thresholds must be 80 percent of the limits."
  }
}

run "alarms_without_topic_warn" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_actions]
}

run "restore_from_snapshot" {
  command = plan

  variables {
    backup = {
      daily_time            = "03:00"
      restore_snapshot_arns = ["arn:aws:elasticache:us-east-1:111122223333:serverlesscachesnapshot:seed"]
    }
  }

  assert {
    condition     = aws_elasticache_serverless_cache.this.snapshot_arns_to_restore[0] == "arn:aws:elasticache:us-east-1:111122223333:serverlesscachesnapshot:seed" && aws_elasticache_serverless_cache.this.daily_snapshot_time == "03:00"
    error_message = "Restore and window must reach the cache."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "App"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "-cache"
  }

  expect_failures = [var.name]
}

run "rejects_reserved_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "rejects_alias_kms_key" {
  command = plan

  variables {
    kms_key_arn = "alias/cache"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_kms_key_id" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_redis_engine" {
  command = plan

  variables {
    engine = "redis"
  }

  expect_failures = [var.engine]
}

run "rejects_engine_version_mismatch" {
  command = plan

  variables {
    major_engine_version = "1.6"
  }

  expect_failures = [var.major_engine_version]
}

run "rejects_memcached_with_access" {
  command = plan

  variables {
    engine = "memcached"
  }

  expect_failures = [var.access]
}

run "rejects_valkey_without_access" {
  command = plan

  variables {
    access = null
  }

  expect_failures = [var.access]
}

run "rejects_empty_access" {
  command = plan

  variables {
    access = {}
  }

  expect_failures = [var.access]
}

run "rejects_users_and_group" {
  command = plan

  variables {
    access = {
      user_group_id = "shared-users"
      users         = { app = {} }
    }
  }

  expect_failures = [var.access]
}

run "rejects_user_key" {
  command = plan

  variables {
    access = { users = { "App_1" = {} } }
  }

  expect_failures = [var.access]
}

run "rejects_off_access_string" {
  command = plan

  variables {
    access = { users = { app = { access_string = "off ~* +@all" } } }
  }

  expect_failures = [var.access]
}

run "rejects_user_group_id" {
  command = plan

  variables {
    access = { user_group_id = "bad--id" }
  }

  expect_failures = [var.access]
}

run "rejects_one_subnet" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_duplicate_subnets" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef0"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_vpc_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-x"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_open_cidr" {
  command = plan

  variables {
    network = {
      vpc_id            = "vpc-0123456789abcdef0"
      subnet_ids        = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_cidr_ipv4 = { world = "0.0.0.0/0" }
    }
  }

  expect_failures = [var.network]
}

run "rejects_ingress_group_id" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0123456789abcdef0"
      subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ingress_security_group_ids = { app = "nope" }
    }
  }

  expect_failures = [var.network]
}

run "rejects_additional_group_id" {
  command = plan

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      additional_security_group_ids = ["nope"]
    }
  }

  expect_failures = [var.network]
}

run "rejects_storage_limit" {
  command = plan

  variables {
    usage_limits = { data_storage_gb = { maximum = 5001 } }
  }

  expect_failures = [var.usage_limits]
}

run "rejects_ecpu_limit" {
  command = plan

  variables {
    usage_limits = { ecpu_per_second = { maximum = 999 } }
  }

  expect_failures = [var.usage_limits]
}

run "rejects_minimum_above_maximum" {
  command = plan

  variables {
    usage_limits = { ecpu_per_second = { minimum = 5000, maximum = 2000 } }
  }

  expect_failures = [var.usage_limits]
}

run "rejects_no_backups" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "rejects_backup_time" {
  command = plan

  variables {
    backup = { daily_time = "24:00" }
  }

  expect_failures = [var.backup]
}

run "rejects_restore_arn" {
  command = plan

  variables {
    backup = { restore_snapshot_arns = ["seed"] }
  }

  expect_failures = [var.backup]
}

run "rejects_unknown_alarm" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_negative_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { evictions = -1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "rejects_subnet_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0fffffffffffffff0"
      availability_zone = "us-east-1b"
    }
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "rejects_subnets_in_one_zone" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  expect_failures = [aws_elasticache_serverless_cache.this]
}

run "rejects_disabled_key" {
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

run "rejects_aws_managed_key" {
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

run "rejects_asymmetric_key" {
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

run "rejects_signing_key" {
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
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_foreign_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "rejects_key_in_other_region" {
  command = plan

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
