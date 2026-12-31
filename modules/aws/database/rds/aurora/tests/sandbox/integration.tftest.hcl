provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

variables {
  application         = "aurora-sbx"
  environment         = "dev"
  name                = "it"
  engine              = "aurora-postgresql"
  engine_version      = "17.7"
  deletion_protection = false
  final_snapshot      = false
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../../network/vpc"
  }

  variables {
    cidr_block = "10.91.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { database = { type = "isolated", cidr_blocks = { us-east-1a = "10.91.0.0/24", us-east-1b = "10.91.1.0/24" } } }
  }
}

run "setup_vpc_ireland" {
  state_key = "vpc-ireland"

  providers = { aws = aws.ireland }

  module {
    source = "../../../network/vpc"
  }

  variables {
    cidr_block = "10.92.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { database = { type = "isolated", cidr_blocks = { eu-west-1a = "10.92.0.0/24", eu-west-1b = "10.92.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../../network/security-group"
  }

  variables {
    description = "Aurora sandbox test"
    vpc_id      = run.setup_vpc.id
  }
}

run "setup_security_group_ireland" {
  state_key = "security-group-ireland"

  providers = { aws = aws.ireland }

  module {
    source = "../../../network/security-group"
  }

  variables {
    description = "Aurora sandbox test"
    vpc_id      = run.setup_vpc_ireland.id
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/rds/*/aurora-sbx-*"] }]
      }
    }
  }
}

run "setup_kms_ireland" {
  state_key = "kms-ireland"

  providers = { aws = aws.ireland }

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "../../../security/secrets-manager"
  }

  variables {
    kms_key_arn             = run.setup_kms.arn
    recovery_window_in_days = 0
  }
}

run "setup_password" {
  state_key = "password"

  module {
    source = "./tests/sandbox/first-password"
  }

  variables {
    secret_arn = run.setup_secret.arn
  }
}

run "postgres" {
  variables {
    instances          = { a = {}, b = {} }
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
  }

  assert {
    condition     = startswith(output.resource_id, "cluster-") && output.port == 5432 && startswith(output.endpoint, "aurora-sbx-dev-it.cluster-")
    error_message = "AWS must make the cluster with the defaults."
  }

  assert {
    condition     = length(distinct([for instance in aws_rds_cluster_instance.this : instance.availability_zone])) == 2
    error_message = "AWS must put two instances into two zones without being told. If not, entries need zones."
  }
}

run "postgres_no_change" {
  command = plan

  variables {
    instances          = { a = {}, b = {} }
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.arn != null && aws_rds_cluster.this.storage_type == "" && output.resource_id == run.postgres.resource_id
    error_message = "A second plan must keep the cluster."
  }
}

run "postgres_with_options" {
  variables {
    instances             = { a = {}, b = {} }
    kms_key_arn           = run.setup_kms.arn
    subnet_ids            = run.setup_vpc.subnet_ids["database"]
    security_group_ids    = [run.setup_security_group.id]
    master_user           = { name = "root1", secret_arn = run.setup_password.arn, password_version = 2 }
    serverless            = { min_capacity = 0.5, max_capacity = 2 }
    endpoints             = { reports = { instances = ["b"] }, all = { type = "any" } }
    data_api              = true
    io_optimized          = true
    insights              = "advanced"
    parameters            = { log_min_duration_statement = "500", shared_preload_libraries = "pg_stat_statements" }
    enhanced_monitoring   = { interval_seconds = 30 }
    logs                  = { create = true, types = ["postgresql", "iam-db-auth-error", "instance"] }
    alarms                = { create = true, thresholds = { connections = 100, deadlocks = 1, local_storage = 1000000 } }
    alerts                = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:${split(":", run.setup_vpc.arn)[4]}:not-there", events = ["failover", "failure", "low_storage", "deletion", "maintenance", "availability", "recovery", "configuration_change"], enabled = false } }
    updates               = { immediately = true }
    backup_retention_days = 1
  }

  assert {
    condition     = output.resource_id == run.postgres.resource_id && length(output.custom_endpoints) == 2 && length(output.alarm_arns) == 8 && aws_rds_cluster.this.enable_http_endpoint && alltrue([for instance in aws_rds_cluster_instance.this : instance.monitoring_interval == 30])
    error_message = "AWS must take every option for the running cluster."
  }
}

run "postgres_with_options_no_change" {
  command = plan

  variables {
    instances             = { a = {}, b = {} }
    kms_key_arn           = run.setup_kms.arn
    subnet_ids            = run.setup_vpc.subnet_ids["database"]
    security_group_ids    = [run.setup_security_group.id]
    master_user           = { name = "root1", secret_arn = run.setup_password.arn, password_version = 2 }
    serverless            = { min_capacity = 0.5, max_capacity = 2 }
    endpoints             = { reports = { instances = ["b"] }, all = { type = "any" } }
    data_api              = true
    io_optimized          = true
    insights              = "advanced"
    parameters            = { log_min_duration_statement = "500", shared_preload_libraries = "pg_stat_statements" }
    enhanced_monitoring   = { interval_seconds = 30 }
    logs                  = { create = true, types = ["postgresql", "iam-db-auth-error", "instance"] }
    alarms                = { create = true, thresholds = { connections = 100, deadlocks = 1, local_storage = 1000000 } }
    alerts                = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:${split(":", run.setup_vpc.arn)[4]}:not-there", events = ["failover", "failure", "low_storage", "deletion", "maintenance", "availability", "recovery", "configuration_change"], enabled = false } }
    updates               = { immediately = true }
    backup_retention_days = 1
  }

  assert {
    condition     = output.resource_id == run.postgres.resource_id && alltrue([for instance in aws_rds_cluster_instance.this : instance.monitoring_interval == 30])
    error_message = "A second plan must keep the cluster and Enhanced Monitoring, which only the instances set."
  }
}

run "postgres_with_proxy" {
  variables {
    instances          = { a = {}, b = {} }
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn, password_version = 2 }
    serverless         = { min_capacity = 0.5, max_capacity = 2 }
    updates            = { immediately = true }
    iam_users          = ["sandbox_app"]
    proxy              = { secrets = { root1 = { arn = run.setup_password.arn, kms_key_arn = run.setup_kms.arn } }, endpoints = { reader = {} } }
  }

  assert {
    condition     = startswith(output.proxy.resource_id, "prx-") && startswith(output.proxy.endpoint, "aurora-sbx-dev-it.proxy-") && length(output.proxy.endpoints) == 1 && output.resource_id == run.postgres.resource_id
    error_message = "AWS must put a proxy with a read-only endpoint in front of the running cluster."
  }
}

run "postgres_becomes_global" {
  variables {
    instances          = { a = {}, b = {} }
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn, password_version = 2 }
    global             = { create = true }
    updates            = { immediately = true }
  }

  assert {
    condition     = output.resource_id == run.postgres.resource_id && contains([for member in aws_rds_global_cluster.this[0].global_cluster_members : member.db_cluster_arn if member.is_writer], output.arn)
    error_message = "The running cluster must become the primary of the global database."
  }
}

run "ireland_joins" {
  state_key = "ireland"

  providers = { aws = aws.ireland }

  variables {
    cluster_name       = "aurora-sbx-dev-it-ireland"
    kms_key_arn        = run.setup_kms_ireland.arn
    subnet_ids         = run.setup_vpc_ireland.subnet_ids["database"]
    security_group_ids = [run.setup_security_group_ireland.id]
    instances          = { a = {} }
    global             = { id = run.postgres_becomes_global.global_id, primary_region = "us-east-1", write_forwarding = true }
  }

  assert {
    condition     = startswith(output.resource_id, "cluster-") && output.global_id == run.postgres_becomes_global.global_id
    error_message = "The second cluster must join."
  }
}

run "ireland_no_change" {
  command   = plan
  state_key = "ireland"

  providers = { aws = aws.ireland }

  variables {
    cluster_name       = "aurora-sbx-dev-it-ireland"
    kms_key_arn        = run.setup_kms_ireland.arn
    subnet_ids         = run.setup_vpc_ireland.subnet_ids["database"]
    security_group_ids = [run.setup_security_group_ireland.id]
    instances          = { a = {} }
    global             = { id = run.postgres_becomes_global.global_id, primary_region = "us-east-1", write_forwarding = true }
  }

  assert {
    condition     = output.resource_id == run.ireland_joins.resource_id
    error_message = "A second plan must keep the second cluster."
  }
}

run "mysql" {
  state_key = "mysql"

  variables {
    instances          = { a = {}, b = {} }
    name               = "my"
    engine             = "aurora-mysql"
    engine_version     = "8.0.mysql_aurora.3.10.0"
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
    instance_class     = "db.t4g.medium"
    parameters         = { long_query_time = "2" }
    logs               = { create = true, types = ["audit", "error", "slowquery"] }

    # One reader is the least and the most, so AWS never adds one that Terraform does not know.
    reader_auto_scaling = {
      max_readers                 = 1
      wait_after_adding_seconds   = 120
      wait_after_removing_seconds = 900

      schedules = {
        sale  = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 1, max = 1, start = "2035-01-01T00:00:00Z", end = "2035-02-01T00:00:00Z" }
        later = { expression = "rate(1 day)", min = 1, max = 1, start = "2035-01-01T00:00:00Z" }
      }
    }
  }

  assert {
    condition     = output.port == 3306 && length(aws_rds_cluster.this.enabled_cloudwatch_logs_exports) == 3
    error_message = "AWS must make a MySQL cluster with its logs."
  }

  assert {
    condition     = aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 120 && aws_appautoscaling_policy.readers[0].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 900
    error_message = "AWS must keep the waiting times of the scaling."
  }

  assert {
    condition     = startswith(aws_appautoscaling_scheduled_action.readers["later"].arn, "arn:") && aws_appautoscaling_scheduled_action.readers["sale"].start_time == "2035-01-01T00:00:00Z" && aws_appautoscaling_scheduled_action.readers["sale"].end_time == "2035-02-01T00:00:00Z"
    error_message = "AWS must accept the schedules and return their dates in UTC."
  }
}

run "mysql_no_change" {
  command   = plan
  state_key = "mysql"

  variables {
    instances          = { a = {}, b = {} }
    name               = "my"
    engine             = "aurora-mysql"
    engine_version     = "8.0.mysql_aurora.3.10.0"
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    master_user        = { name = "root1", secret_arn = run.setup_password.arn }
    instance_class     = "db.t4g.medium"
    parameters         = { long_query_time = "2" }
    logs               = { create = true, types = ["audit", "error", "slowquery"] }

    # One reader is the least and the most, so AWS never adds one that Terraform does not know.
    reader_auto_scaling = {
      max_readers                 = 1
      wait_after_adding_seconds   = 120
      wait_after_removing_seconds = 900

      schedules = {
        sale  = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 1, max = 1, start = "2035-01-01T00:00:00Z", end = "2035-02-01T00:00:00Z" }
        later = { expression = "rate(1 day)", min = 1, max = 1, start = "2035-01-01T00:00:00Z" }
      }
    }
  }

  assert {
    condition     = output.resource_id == run.mysql.resource_id && length(aws_appautoscaling_scheduled_action.readers) == 2
    error_message = "A second plan must keep the cluster, its scaling and its schedules."
  }
}

run "clone" {
  state_key = "clone"

  variables {
    name               = "clone"
    engine             = "aurora-mysql"
    engine_version     = "8.0.mysql_aurora.3.10.0"
    kms_key_arn        = run.setup_kms.arn
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    instances          = { a = {} }
    serverless         = { min_capacity = 0, max_capacity = 1 }
    restore            = { source_cluster_id = run.mysql.id, clone = true }
  }

  expect_failures = [check.extended_support]

  assert {
    condition     = output.resource_id != run.mysql.resource_id && aws_rds_cluster.this.storage_encrypted
    error_message = "AWS must clone the cluster, encrypted."
  }
}
