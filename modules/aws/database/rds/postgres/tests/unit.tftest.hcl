# Unit tests. Mock provider only: no AWS calls, no credentials, account 111122223333.
# override_during = plan makes mocked computed values (instance ARN, DbiResourceId, endpoint, the
# managed master user secret) known at plan, so every run is command = plan. Needs Terraform 1.11 or
# later. The children (log-group, alarm, iam/role) run for real under the same mock.
# The same setting also fills optional and computed attributes the module leaves null
# (availability_zone, backup_window, iops, db_name, the Performance Insights key and retention when
# PI is off, monitoring_role_arn when monitoring is off) with random mock values, so runs do not
# assert those as null; they assert the module inputs or outputs that control them instead.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_rds_engine_version" {
    defaults = {
      parameter_group_family = "postgres17"
      status                 = "available"
      exportable_log_types   = ["postgresql", "upgrade", "iam-db-auth-error"]
      version_actual         = "17.4"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
      owner_id          = "111122223333"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      vpc_id = "vpc-0123456789abcdef0"
      name   = "orders-dev-ledger-db"
    }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      arn         = "arn:aws:rds:us-east-1:111122223333:db:orders-dev-ledger"
      resource_id = "db-ABCDEFGHIJKLMNOPQRSTUVWXY2"
      endpoint    = "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com:5432"
      address     = "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com"
      master_user_secret = [
        {
          secret_arn    = "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!db-0d4b3c7e-AbCdEf"
          kms_key_id    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
          secret_status = "active"
        },
      ]
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-ledger-monitoring"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/rds/instance/orders-dev-ledger/postgresql"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-ledger-mock"
    }
  }
}

# The second subnet (index 1) sits in another AZ, so the default subnet pair spans two AZs of one VPC.
override_data {
  target = data.aws_subnet.this["1"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "us-east-1b"
    owner_id          = "111122223333"
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  network = {
    subnet_ids         = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02"]
    security_group_ids = ["sg-0aaaaaaaaaaaaaa01"]
  }

  database = {
    instance_class = "db.t4g.medium"
    engine_version = "17"
  }
}

# ---------------------------------------------------------------------------------------------
# Defaults
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_db_instance.this.identifier == "orders-dev-ledger" && output.name == "orders-dev-ledger"
    error_message = "A rendered name of 63 characters or fewer is the identifier."
  }

  assert {
    condition     = aws_db_instance.this.engine == "postgres" && aws_db_instance.this.engine_version == "17" && aws_db_instance.this.license_model == "postgresql-license"
    error_message = "The engine is postgres at the given version with the PostgreSQL license."
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted && aws_db_instance.this.kms_key_id == var.kms_key_arn
    error_message = "Storage is encrypted with the caller key."
  }

  assert {
    condition     = aws_db_instance.this.manage_master_user_password && aws_db_instance.this.master_user_secret_kms_key_id == var.kms_key_arn && aws_db_instance.this.password == null && aws_db_instance.this.password_wo == null
    error_message = "The master password is RDS-managed, its secret is encrypted with the caller key, and no password is set."
  }

  assert {
    condition     = aws_db_instance.this.performance_insights_enabled && aws_db_instance.this.performance_insights_kms_key_id == var.kms_key_arn && aws_db_instance.this.performance_insights_retention_period == 7 && aws_db_instance.this.database_insights_mode == "standard"
    error_message = "Performance Insights is on for 7 days with the caller key, Database Insights standard."
  }

  assert {
    condition     = aws_db_instance.this.deletion_protection && !aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == "orders-dev-ledger-final" && !aws_db_instance.this.delete_automated_backups
    error_message = "Deletion protection is on, a final snapshot <identifier>-final is kept, automated backups are kept."
  }

  assert {
    condition     = aws_db_instance.this.multi_az && !aws_db_instance.this.publicly_accessible
    error_message = "Multi-AZ by default and never public."
  }

  assert {
    condition     = aws_db_instance.this.backup_retention_period == 7 && aws_db_instance.this.copy_tags_to_snapshot
    error_message = "Automated backups are kept 7 days and snapshots carry the tags."
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 20 && aws_db_instance.this.max_allocated_storage == 100 && aws_db_instance.this.storage_type == "gp3" && !aws_db_instance.this.dedicated_log_volume
    error_message = "Storage defaults: gp3, 20 GiB, autoscaling to 100 GiB."
  }

  assert {
    condition     = aws_db_instance.this.auto_minor_version_upgrade && !aws_db_instance.this.allow_major_version_upgrade && !aws_db_instance.this.apply_immediately && aws_db_instance.this.engine_lifecycle_support == "open-source-rds-extended-support-disabled"
    error_message = "Minor upgrades on, major upgrades off, changes wait for the window, Extended Support off."
  }

  assert {
    condition     = aws_db_instance.this.port == 5432 && aws_db_instance.this.username == "dbadmin" && aws_db_instance.this.iam_database_authentication_enabled
    error_message = "Port 5432, master user dbadmin, IAM authentication on."
  }

  assert {
    condition     = aws_db_instance.this.vpc_security_group_ids == toset(["sg-0aaaaaaaaaaaaaa01"]) && aws_db_instance.this.db_subnet_group_name == "orders-dev-ledger-sng"
    error_message = "The instance uses the caller's security groups and the module subnet group."
  }

  assert {
    condition     = aws_db_subnet_group.this.name == "orders-dev-ledger-sng" && aws_db_subnet_group.this.subnet_ids == toset(var.network.subnet_ids) && output.db_subnet_group_name == "orders-dev-ledger-sng"
    error_message = "The subnet group is <identifier>-sng over network.subnet_ids."
  }

  assert {
    condition     = aws_db_parameter_group.this.name == "orders-dev-ledger-postgres17" && aws_db_parameter_group.this.family == "postgres17" && aws_db_instance.this.parameter_group_name == "orders-dev-ledger-postgres17" && output.parameter_group_name == "orders-dev-ledger-postgres17"
    error_message = "The parameter group is <identifier>-<family> with the family from the engine version."
  }

  assert {
    condition     = contains([for p in aws_db_parameter_group.this.parameter : "${p.name}=${p.value}:${p.apply_method}"], "rds.force_ssl=1:immediate") && length(aws_db_parameter_group.this.parameter) == 1
    error_message = "rds.force_ssl = 1 is set (immediate) and nothing else by default."
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["postgresql", "upgrade"]) && toset(keys(module.log_group)) == toset(["postgresql", "upgrade"])
    error_message = "One log group per export: postgresql and upgrade by default."
  }

  assert {
    condition     = module.log_group["postgresql"].name == "/aws/rds/instance/orders-dev-ledger/postgresql" && module.log_group["upgrade"].name == "/aws/rds/instance/orders-dev-ledger/upgrade"
    error_message = "Log groups are named /aws/rds/instance/<identifier>/<type>, the names RDS writes to."
  }

  assert {
    condition     = alltrue([for group in module.log_group : group.kms_key_arn == var.kms_key_arn])
    error_message = "Every log group is encrypted with the caller key."
  }

  assert {
    condition     = toset(keys(output.log_group_arns)) == toset(["postgresql", "upgrade"])
    error_message = "log_group_arns is keyed by log type."
  }

  assert {
    condition     = aws_db_instance.this.monitoring_interval == 60 && aws_db_instance.this.monitoring_role_arn == "arn:aws:iam::111122223333:role/orders-dev-ledger-monitoring" && output.role_arn == aws_db_instance.this.monitoring_role_arn
    error_message = "Enhanced Monitoring runs every 60 seconds with the module role."
  }

  assert {
    condition     = toset(keys(module.monitoring_role)) == toset(["this"]) && module.monitoring_role["this"].name == "orders-dev-ledger-monitoring"
    error_message = "One monitoring role named <rendered_name>-monitoring."
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(local.alarms) == 0
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = output.id == "db-ABCDEFGHIJKLMNOPQRSTUVWXY2" && output.arn == "arn:aws:rds:us-east-1:111122223333:db:orders-dev-ledger"
    error_message = "id is the DbiResourceId; arn is the instance ARN."
  }

  assert {
    condition     = output.master_user_secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!db-0d4b3c7e-AbCdEf" && output.master_username == "dbadmin"
    error_message = "master_user_secret_arn is read from the managed secret; master_username is set."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn && output.endpoint == "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com:5432" && output.address == "orders-dev-ledger.c0ffee123456.us-east-1.rds.amazonaws.com" && output.port == 5432
    error_message = "kms_key_arn, endpoint, address and port are exported."
  }

  assert {
    condition     = aws_db_instance.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-ledger", ManagedBy = "Terraform" })
    error_message = "The instance carries the four governance tags."
  }
}

run "monitoring_role_policy" {
  command = plan

  assert {
    condition     = local.db_instance_arn == "arn:aws:rds:us-east-1:111122223333:db:orders-dev-ledger"
    error_message = "The trust policy's aws:SourceArn is the instance ARN built from the identifier."
  }

  assert {
    condition = jsondecode(local.monitoring_policy).Statement == [
      {
        Sid      = "RDSOSMetricsLogGroup"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:PutRetentionPolicy", "logs:DescribeLogStreams"]
        Resource = "arn:aws:logs:us-east-1:111122223333:log-group:RDSOSMetrics"
      },
      {
        Sid      = "RDSOSMetricsLogStreams"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams", "logs:GetLogEvents"]
        Resource = "arn:aws:logs:us-east-1:111122223333:log-group:RDSOSMetrics:log-stream:*"
      },
    ]
    error_message = "The inline policy covers only the RDSOSMetrics log group and its streams, with no wildcard action."
  }
}

# ---------------------------------------------------------------------------------------------
# Identifier (D3)
# ---------------------------------------------------------------------------------------------

run "identifier_63_unchanged" {
  command = plan

  variables {
    application = "payments"
    environment = "staging"
    name        = "ledger-primary-reporting-database-replica-zzzz"
  }

  assert {
    condition     = length(local.rendered_name) == 63 && aws_db_instance.this.identifier == local.rendered_name
    error_message = "A rendered name of exactly 63 characters is used unchanged."
  }
}

run "identifier_hash_vector_long_name" {
  command = plan

  variables {
    application = "payments-platform"
    environment = "staging"
    name        = "transaction-ledger-primary-reporting-database-a"
  }

  assert {
    condition     = length(local.rendered_name) == 73 && aws_db_instance.this.identifier == "payments-platform-staging-transaction-ledger-primary-repo-9cbb4"
    error_message = "73 characters give the first 57 characters, a hyphen and the first 5 MD5 hex characters."
  }

  assert {
    condition     = length(aws_db_instance.this.identifier) == 63 && aws_db_subnet_group.this.name == "payments-platform-staging-transaction-ledger-primary-repo-9cbb4-sng" && aws_db_instance.this.final_snapshot_identifier == "payments-platform-staging-transaction-ledger-primary-repo-9cbb4-final"
    error_message = "Sub-resource names derive from the hashed identifier."
  }

  assert {
    condition     = module.log_group["postgresql"].name == "/aws/rds/instance/payments-platform-staging-transaction-ledger-primary-repo-9cbb4/postgresql"
    error_message = "Log group names use the hashed identifier, the name RDS writes to."
  }
}

run "identifier_hash_vector_trailing_hyphen" {
  command = plan

  variables {
    application = "app"
    environment = "prod"
    name        = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx-yyyyyyyyyy"
  }

  assert {
    condition     = length(local.rendered_name) == 67 && substr(local.rendered_name, 56, 1) == "-"
    error_message = "Vector precondition: 67 characters with a hyphen at index 56."
  }

  assert {
    condition     = aws_db_instance.this.identifier == "app-prod-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx-78598" && length(aws_db_instance.this.identifier) == 62 && !strcontains(aws_db_instance.this.identifier, "--")
    error_message = "The trailing hyphen of the 57-character prefix is trimmed: 56 characters, a hyphen and the hash, no double hyphen."
  }
}

# ---------------------------------------------------------------------------------------------
# Tags, switches and options
# ---------------------------------------------------------------------------------------------

run "governance_tags_win" {
  command = plan

  variables {
    tags = { Name = "custom", ManagedBy = "someone", Team = "data" }
  }

  assert {
    condition     = aws_db_instance.this.tags["Name"] == "orders-dev-ledger" && aws_db_instance.this.tags["ManagedBy"] == "Terraform" && aws_db_instance.this.tags["Team"] == "data"
    error_message = "Caller tags merge first and governance tags win."
  }

  assert {
    condition     = aws_db_subnet_group.this.tags["Name"] == "orders-dev-ledger-sng" && aws_db_parameter_group.this.tags["Name"] == "orders-dev-ledger-postgres17" && aws_db_parameter_group.this.tags["Team"] == "data"
    error_message = "Sub-resources override only Name."
  }
}

run "monitoring_off" {
  command = plan

  variables {
    monitoring = { enhanced_interval = 0 }
  }

  assert {
    condition     = length(module.monitoring_role) == 0 && output.role_arn == null && aws_db_instance.this.monitoring_interval == 0
    error_message = "enhanced_interval = 0 creates no role and role_arn is null."
  }
}

run "performance_insights_off" {
  command = plan

  variables {
    monitoring = { performance_insights_enabled = false }
  }

  assert {
    condition     = !aws_db_instance.this.performance_insights_enabled && aws_db_instance.this.performance_insights_kms_key_id != var.kms_key_arn && aws_db_instance.this.performance_insights_retention_period != 7
    error_message = "With Performance Insights off, the module sends no PI key or retention (the mock fills the computed attributes with other values)."
  }
}

run "database_insights_advanced" {
  command = plan

  variables {
    monitoring = { database_insights_mode = "advanced", performance_insights_retention_in_days = 465 }
  }

  assert {
    condition     = aws_db_instance.this.database_insights_mode == "advanced" && aws_db_instance.this.performance_insights_retention_period == 465
    error_message = "Advanced mode with 465 days of retention is accepted."
  }
}

run "single_az_pinned" {
  command = plan

  variables {
    ha = { multi_az = false, availability_zone = "us-east-1b" }
  }

  assert {
    condition     = !aws_db_instance.this.multi_az && aws_db_instance.this.availability_zone == "us-east-1b"
    error_message = "A Single-AZ instance can be pinned to an AZ of its subnets."
  }
}

run "database_options" {
  command = plan

  variables {
    network = {
      subnet_ids         = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02"]
      security_group_ids = ["sg-0aaaaaaaaaaaaaa01", "sg-0aaaaaaaaaaaaaa02"]
      port               = 6432
    }
    database = {
      instance_class     = "db.r7g.large"
      engine_version     = "17.4"
      master_username    = "ledger_admin"
      db_name            = "ledger"
      iam_authentication = true
      parameters = {
        log_min_duration_statement = { value = "500" }
        shared_preload_libraries   = { value = "pg_stat_statements", apply_method = "pending-reboot" }
        log_connections            = { value = "1", apply_method = "immediate" }
      }
    }
    maintenance = { auto_minor_version_upgrade = false, extended_support = true }
    logging     = { exports = ["postgresql", "upgrade", "iam-db-auth-error"], retention_in_days = 365 }
  }

  assert {
    condition     = aws_db_instance.this.port == 6432 && aws_db_instance.this.username == "ledger_admin" && aws_db_instance.this.db_name == "ledger" && length(aws_db_instance.this.vpc_security_group_ids) == 2
    error_message = "Port, master user, database name and security groups follow the inputs."
  }

  assert {
    condition = toset([for p in aws_db_parameter_group.this.parameter : "${p.name}=${p.value}:${p.apply_method}"]) == toset([
      "rds.force_ssl=1:immediate",
      "log_min_duration_statement=500:pending-reboot",
      "shared_preload_libraries=pg_stat_statements:pending-reboot",
      "log_connections=1:immediate",
    ])
    error_message = "Caller parameters default to pending-reboot and sit beside rds.force_ssl."
  }

  assert {
    condition     = aws_db_instance.this.engine_lifecycle_support == "open-source-rds-extended-support" && !aws_db_instance.this.auto_minor_version_upgrade
    error_message = "extended_support = true opts into RDS Extended Support."
  }

  assert {
    condition     = toset(keys(module.log_group)) == toset(["postgresql", "upgrade", "iam-db-auth-error"]) && module.log_group["iam-db-auth-error"].name == "/aws/rds/instance/orders-dev-ledger/iam-db-auth-error"
    error_message = "iam-db-auth-error gets its own log group when IAM authentication is on."
  }
}

run "provisioned_iops_storage" {
  command = plan

  variables {
    storage = { type = "io2", allocated = 400, max_allocated = 1000, iops = 12000, dedicated_log_volume = true }
  }

  assert {
    condition     = aws_db_instance.this.storage_type == "io2" && aws_db_instance.this.iops == 12000 && aws_db_instance.this.dedicated_log_volume && aws_db_instance.this.max_allocated_storage == 1000
    error_message = "io2 with 12000 IOPS (30 per GiB) and a dedicated log volume is accepted."
  }
}

run "gp3_provisioned_performance" {
  command = plan

  variables {
    storage = { type = "gp3", allocated = 400, max_allocated = 0, iops = 16000, throughput = 1000 }
  }

  assert {
    condition     = aws_db_instance.this.iops == 16000 && aws_db_instance.this.storage_throughput == 1000 && aws_db_instance.this.max_allocated_storage == 0
    error_message = "gp3 from 400 GiB takes IOPS and throughput; max_allocated = 0 turns autoscaling off."
  }
}

run "io2_iops_above_io1_ratio" {
  command = plan

  variables {
    storage = { type = "io2", allocated = 100, max_allocated = 200, iops = 20000 }
  }

  assert {
    condition     = aws_db_instance.this.storage_type == "io2" && aws_db_instance.this.iops == 20000
    error_message = "io2 accepts 200 IOPS per GiB, above the io1 cap of 50 and within the module's io2 bound of 500."
  }
}

run "gp3_throughput_at_baseline_ratio" {
  command = plan

  variables {
    storage = { allocated = 400, max_allocated = 500, throughput = 3000 }
  }

  assert {
    condition     = aws_db_instance.this.storage_throughput == 3000
    error_message = "gp3 from 400 GiB accepts 3000 MiBps without iops (0.25 x the 12000 baseline)."
  }
}

run "windows_and_protection" {
  command = plan

  variables {
    backup      = { retention_in_days = 14, window = "03:00-03:30" }
    maintenance = { window = "sun:23:30-mon:00:30" }
    protection  = { final_snapshot_identifier = "ledger-final-2026" }
  }

  assert {
    condition     = aws_db_instance.this.backup_window == "03:00-03:30" && aws_db_instance.this.maintenance_window == "sun:23:30-mon:00:30" && aws_db_instance.this.backup_retention_period == 14
    error_message = "Non-overlapping windows across the week wrap are accepted."
  }

  assert {
    condition     = aws_db_instance.this.final_snapshot_identifier == "ledger-final-2026"
    error_message = "final_snapshot_identifier overrides the deterministic default."
  }
}

run "alarms_on" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["cpu_utilization", "free_storage_space", "freeable_memory", "read_latency", "write_latency", "maximum_used_transaction_ids"])
    error_message = "Alarms on create every key except database_connections, which has no default threshold."
  }

  assert {
    condition     = local.alarms["free_storage_space"].threshold == 2147483648
    error_message = "free_storage_space defaults to 10% of storage.allocated (20 GiB) in bytes."
  }

  assert {
    condition     = alltrue([for alarm in local.alarms : alarm.namespace == "AWS/RDS" && alarm.dimensions == { DBInstanceIdentifier = "orders-dev-ledger" } && alarm.treat_missing_data == "missing" && alarm.period == 60])
    error_message = "Every alarm watches AWS/RDS for this instance with treat_missing_data = missing."
  }

  assert {
    condition     = module.alarm.alarm_names["cpu_utilization"] == "orders-dev-ledger-cpu_utilization"
    error_message = "Alarm names are <rendered_name>-<key>."
  }
}

run "alarms_thresholds_and_disabled" {
  command = plan

  variables {
    storage = { allocated = 50, max_allocated = 200 }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["write_latency"]
      thresholds    = { database_connections = 400, cpu_utilization = 75 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["cpu_utilization", "free_storage_space", "freeable_memory", "database_connections", "read_latency", "maximum_used_transaction_ids"])
    error_message = "database_connections appears with a threshold; write_latency is disabled."
  }

  assert {
    condition     = local.alarms["database_connections"].threshold == 400 && local.alarms["cpu_utilization"].threshold == 75 && local.alarms["free_storage_space"].threshold == 5368709120
    error_message = "Thresholds override defaults; free_storage_space follows storage.allocated."
  }
}

# ---------------------------------------------------------------------------------------------
# Checks (warnings)
# ---------------------------------------------------------------------------------------------

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

run "engine_minor_pin_with_auto_upgrade_warns" {
  command = plan

  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17.4" }
  }

  expect_failures = [check.engine_version_pin]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: identity and tags (V1 to V3)
# ---------------------------------------------------------------------------------------------

# V1
run "environment_invalid_fails" {
  command = plan
  variables {
    environment = "qa"
  }
  expect_failures = [var.environment]
}

# V2
run "application_invalid_fails" {
  command = plan
  variables {
    application = "Orders"
  }
  expect_failures = [var.application]
}

# V2
run "application_leading_digit_fails" {
  command = plan
  variables {
    application = "1orders"
  }
  expect_failures = [var.application]
}

# V2
run "name_double_hyphen_fails" {
  command = plan
  variables {
    name = "ledger--primary"
  }
  expect_failures = [var.name]
}

# V2
run "rendered_name_too_long_fails" {
  command = plan
  variables {
    name = format("a%0245d", 0)
  }
  expect_failures = [var.name]
}

# V3
run "tags_too_many_after_merge_fails" {
  command = plan
  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }
  expect_failures = [var.tags]
}

# V3
run "tags_invalid_characters_fails" {
  command = plan
  variables {
    tags = { "team!" = "data" }
  }
  expect_failures = [var.tags]
}

# V3
run "tags_aws_prefix_fails" {
  command = plan
  variables {
    tags = { "AWS:owner" = "data" }
  }
  expect_failures = [var.tags]
}

# V3
run "tags_rds_prefix_fails" {
  command = plan
  variables {
    tags = { "rds:owner" = "data" }
  }
  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: key and boundary (V4, V5, L1)
# ---------------------------------------------------------------------------------------------

# A missing or null kms_key_arn is a hard Terraform error (required, nullable = false) raised before
# validation runs, so expect_failures cannot catch it and no run tests it.

# V4
run "kms_alias_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/ledger"
  }
  expect_failures = [var.kms_key_arn]
}

# V4
run "kms_key_id_fails" {
  command = plan
  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

# V5
run "permissions_boundary_invalid_fails" {
  command = plan
  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }
  expect_failures = [var.permissions_boundary_arn]
}

# L1 (1)
run "kms_disabled_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# L1 (2)
run "kms_aws_managed_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# L1 (3)
run "kms_wrong_spec_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# L1 (4)
run "kms_wrong_usage_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# L1 (5)
run "kms_other_account_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# L1 (6)
run "kms_other_region_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: network and HA (V6 to V9)
# ---------------------------------------------------------------------------------------------

# V6
run "subnets_too_few_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01"], security_group_ids = ["sg-0aaaaaaaaaaaaaa01"] }
  }
  expect_failures = [var.network]
}

# V6
run "subnets_too_many_fails" {
  command = plan
  variables {
    network = { subnet_ids = [for index in range(21) : format("subnet-0aaaaaaaaaaaaa%03d", index)], security_group_ids = ["sg-0aaaaaaaaaaaaaa01"] }
  }
  expect_failures = [var.network]
}

# V6
run "subnet_id_pattern_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01", "sn-02"], security_group_ids = ["sg-0aaaaaaaaaaaaaa01"] }
  }
  expect_failures = [var.network]
}

# V6
run "subnet_id_duplicate_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa01"], security_group_ids = ["sg-0aaaaaaaaaaaaaa01"] }
  }
  expect_failures = [var.network]
}

# V6 late: both subnets in one AZ.
run "subnets_one_az_fails" {
  command = plan
  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }
  expect_failures = [aws_db_subnet_group.this]
}

# V6 late: subnets in two VPCs.
run "subnets_two_vpcs_fails" {
  command = plan
  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id            = "vpc-0fedcba9876543210"
      availability_zone = "us-east-1b"
    }
  }
  expect_failures = [aws_db_subnet_group.this]
}

# V7
run "security_groups_empty_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02"], security_group_ids = [] }
  }
  expect_failures = [var.network]
}

# V7
run "security_group_id_pattern_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02"], security_group_ids = ["default"] }
  }
  expect_failures = [var.network]
}

# V7
run "security_group_id_duplicate_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02"], security_group_ids = ["sg-0aaaaaaaaaaaaaa01", "sg-0aaaaaaaaaaaaaa01"] }
  }
  expect_failures = [var.network]
}

# V7 late: the VPC's default security group.
run "security_group_default_fails" {
  command = plan
  override_data {
    target = data.aws_security_group.this["0"]
    values = {
      vpc_id = "vpc-0123456789abcdef0"
      name   = "default"
    }
  }
  expect_failures = [data.aws_security_group.this["0"]]
}

# V7 late: a security group in another VPC.
run "security_group_other_vpc_fails" {
  command = plan
  override_data {
    target = data.aws_security_group.this["0"]
    values = {
      vpc_id = "vpc-0fedcba9876543210"
      name   = "orders-dev-ledger-db"
    }
  }
  expect_failures = [data.aws_security_group.this["0"]]
}

# V8
run "port_out_of_range_fails" {
  command = plan
  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02"], security_group_ids = ["sg-0aaaaaaaaaaaaaa01"], port = 1149 }
  }
  expect_failures = [var.network]
}

# V9
run "multi_az_with_availability_zone_fails" {
  command = plan
  variables {
    ha = { multi_az = true, availability_zone = "us-east-1a" }
  }
  expect_failures = [var.ha]
}

# V9 late: the pinned AZ is not an AZ of the subnets.
run "availability_zone_outside_subnets_fails" {
  command = plan
  variables {
    ha = { multi_az = false, availability_zone = "us-east-1c" }
  }
  expect_failures = [aws_db_instance.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: database (V11 to V15)
# ---------------------------------------------------------------------------------------------

# V11
run "engine_version_format_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17.4.1" }
  }
  expect_failures = [var.database]
}

# V11 late: the version is not available.
run "engine_version_not_available_fails" {
  command = plan
  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      parameter_group_family = "postgres17"
      status                 = "deprecated"
      exportable_log_types   = ["postgresql", "upgrade", "iam-db-auth-error"]
      version_actual         = "17.1"
    }
  }
  expect_failures = [data.aws_rds_engine_version.this]
}

# V12
run "instance_class_invalid_fails" {
  command = plan
  variables {
    database = { instance_class = "t4g.medium", engine_version = "17" }
  }
  expect_failures = [var.database]
}

# V13
run "master_username_too_long_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17", master_username = "administrator_0001" }
  }
  expect_failures = [var.database]
}

# V13
run "master_username_leading_digit_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17", master_username = "1admin" }
  }
  expect_failures = [var.database]
}

# V14
run "db_name_invalid_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17", db_name = "ledger-db" }
  }
  expect_failures = [var.database]
}

# V15
run "parameters_force_ssl_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17", parameters = { "rds.force_ssl" = { value = "0" } } }
  }
  expect_failures = [var.database]
}

# V15
run "parameters_apply_method_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17", parameters = { work_mem = { value = "65536", apply_method = "later" } } }
  }
  expect_failures = [var.database]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: storage (V16 to V21)
# ---------------------------------------------------------------------------------------------

# V16
run "storage_type_invalid_fails" {
  command = plan
  variables {
    storage = { type = "gp2" }
  }
  expect_failures = [var.storage]
}

# V17
run "storage_allocated_gp3_too_small_fails" {
  command = plan
  variables {
    storage = { allocated = 10, max_allocated = 0 }
  }
  expect_failures = [var.storage]
}

# V17
run "storage_allocated_io1_too_small_fails" {
  command = plan
  variables {
    storage = { type = "io1", allocated = 50, max_allocated = 0, iops = 1000 }
  }
  expect_failures = [var.storage]
}

# V18
run "storage_max_allocated_too_close_fails" {
  command = plan
  variables {
    storage = { allocated = 100, max_allocated = 105 }
  }
  expect_failures = [var.storage]
}

# V19
run "storage_gp3_iops_below_400_gib_fails" {
  command = plan
  variables {
    storage = { allocated = 100, max_allocated = 200, iops = 12000 }
  }
  expect_failures = [var.storage]
}

# V19
run "storage_io1_without_iops_fails" {
  command = plan
  variables {
    storage = { type = "io1", allocated = 100, max_allocated = 200 }
  }
  expect_failures = [var.storage]
}

# V19: io1 above 50 IOPS per GiB (60 per GiB).
run "storage_io1_iops_ratio_fails" {
  command = plan
  variables {
    storage = { type = "io1", allocated = 100, max_allocated = 200, iops = 6000 }
  }
  expect_failures = [var.storage]
}

# V19: io2 above the 500 IOPS per GiB bound the module applies (600 per GiB).
run "storage_io2_iops_ratio_fails" {
  command = plan
  variables {
    storage = { type = "io2", allocated = 100, max_allocated = 0, iops = 60000 }
  }
  expect_failures = [var.storage]
}

# V19: with autoscaling on, IOPS below 0.5 per GiB of max_allocated (1000 < 0.5 x 4000).
run "storage_iops_below_half_of_max_allocated_fails" {
  command = plan
  variables {
    storage = { type = "io1", allocated = 100, max_allocated = 4000, iops = 1000 }
  }
  expect_failures = [var.storage]
}

# V20
run "storage_throughput_below_400_gib_fails" {
  command = plan
  variables {
    storage = { allocated = 100, max_allocated = 200, throughput = 500 }
  }
  expect_failures = [var.storage]
}

# V20
run "storage_throughput_on_io1_fails" {
  command = plan
  variables {
    storage = { type = "io1", allocated = 400, max_allocated = 500, iops = 3000, throughput = 500 }
  }
  expect_failures = [var.storage]
}

# V34: gp3 throughput above 0.25 MiBps per IOPS (4000 > 0.25 x 12000).
run "storage_gp3_throughput_iops_ratio_fails" {
  command = plan
  variables {
    storage = { allocated = 400, max_allocated = 500, iops = 12000, throughput = 4000 }
  }
  expect_failures = [var.storage]
}

# V21
run "storage_dedicated_log_volume_on_gp3_fails" {
  command = plan
  variables {
    storage = { dedicated_log_volume = true }
  }
  expect_failures = [var.storage]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: backup, maintenance, logging (V22 to V25)
# ---------------------------------------------------------------------------------------------

# V22
run "backup_retention_zero_fails" {
  command = plan
  variables {
    backup = { retention_in_days = 0 }
  }
  expect_failures = [var.backup]
}

# V23
run "backup_window_format_fails" {
  command = plan
  variables {
    backup = { window = "3:00-4:00" }
  }
  expect_failures = [var.backup]
}

# V23
run "backup_window_too_short_fails" {
  command = plan
  variables {
    backup = { window = "03:00-03:20" }
  }
  expect_failures = [var.backup]
}

# V23
run "maintenance_window_format_fails" {
  command = plan
  variables {
    maintenance = { window = "Sun:05:00-Sun:06:00" }
  }
  expect_failures = [var.maintenance]
}

# V23
run "maintenance_window_too_short_fails" {
  command = plan
  variables {
    maintenance = { window = "sun:05:00-sun:05:15" }
  }
  expect_failures = [var.maintenance]
}

# V23: the daily backup window falls inside Monday 00:00 to 00:30 of the maintenance window.
run "windows_overlap_fails" {
  command = plan
  variables {
    backup      = { window = "00:00-00:30" }
    maintenance = { window = "sun:23:30-mon:00:30" }
  }
  expect_failures = [var.backup]
}

# V24
run "log_exports_empty_fails" {
  command = plan
  variables {
    logging = { exports = [] }
  }
  expect_failures = [var.logging]
}

# V24
run "log_exports_unknown_fails" {
  command = plan
  variables {
    logging = { exports = ["postgresql", "audit"] }
  }
  expect_failures = [var.logging]
}

# V24
run "log_export_iam_auth_without_iam_auth_fails" {
  command = plan
  variables {
    database = { instance_class = "db.t4g.medium", engine_version = "17", iam_authentication = false }
    logging  = { exports = ["postgresql", "iam-db-auth-error"] }
  }
  expect_failures = [var.logging]
}

# V24 late: the engine version cannot export the type.
run "log_export_not_exportable_fails" {
  command = plan
  variables {
    logging = { exports = ["postgresql", "iam-db-auth-error"] }
  }
  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      parameter_group_family = "postgres17"
      status                 = "available"
      exportable_log_types   = ["postgresql", "upgrade"]
      version_actual         = "17.4"
    }
  }
  expect_failures = [data.aws_rds_engine_version.this]
}

# V25
run "log_retention_invalid_fails" {
  command = plan
  variables {
    logging = { retention_in_days = 45 }
  }
  expect_failures = [var.logging]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: monitoring and protection (V26 to V30)
# ---------------------------------------------------------------------------------------------

# V26
run "enhanced_interval_invalid_fails" {
  command = plan
  variables {
    monitoring = { enhanced_interval = 20 }
  }
  expect_failures = [var.monitoring]
}

# V27
run "performance_insights_retention_invalid_fails" {
  command = plan
  variables {
    monitoring = { performance_insights_retention_in_days = 30 }
  }
  expect_failures = [var.monitoring]
}

# V28
run "database_insights_mode_invalid_fails" {
  command = plan
  variables {
    monitoring = { database_insights_mode = "premium" }
  }
  expect_failures = [var.monitoring]
}

# V28
run "database_insights_advanced_short_retention_fails" {
  command = plan
  variables {
    monitoring = { database_insights_mode = "advanced", performance_insights_retention_in_days = 434 }
  }
  expect_failures = [var.monitoring]
}

# V29
run "performance_insights_off_with_retention_fails" {
  command = plan
  variables {
    monitoring = { performance_insights_enabled = false, performance_insights_retention_in_days = 31 }
  }
  expect_failures = [var.monitoring]
}

# V30
run "final_snapshot_identifier_invalid_fails" {
  command = plan
  variables {
    protection = { final_snapshot_identifier = "ledger--final" }
  }
  expect_failures = [var.protection]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: alarms (V32, V33)
# ---------------------------------------------------------------------------------------------

# V32
run "alarm_threshold_unknown_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", thresholds = { cpu = 80 } }
  }
  expect_failures = [var.alarms]
}

# V32
run "alarm_disabled_unknown_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", disabled = ["replica_lag"] }
  }
  expect_failures = [var.alarms]
}

# V32
run "alarm_threshold_negative_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", thresholds = { cpu_utilization = -1 } }
  }
  expect_failures = [var.alarms]
}

# V33
run "alarm_sns_topic_arn_invalid_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops-alerts" }
  }
  expect_failures = [var.alarms]
}
