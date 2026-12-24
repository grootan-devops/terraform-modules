provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "oregon"
  region = "us-west-2"
}

variables {
  application           = "rds-sbx"
  environment           = "dev"
  name                  = "it"
  engine                = "postgres"
  engine_version        = "17"
  instance_class        = "db.t4g.micro"
  multi_az              = false
  backup_retention_days = 1
  deletion_protection   = false
  final_snapshot        = false
  updates               = { immediately = true }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../../network/vpc"
  }

  variables {
    name       = "vpc"
    cidr_block = "10.91.0.0/16"
    encryption = "aws_key"
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets    = { database = { type = "isolated", cidr_blocks = { us-east-1a = "10.91.0.0/24", us-east-1b = "10.91.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../../../network/security-group"
  }

  variables {
    name        = "database"
    description = "RDS sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.91.0.0/16", from_port = 5432 } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    name                    = "key"
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/rds/*/rds-sbx-dev-*"] }]
      }
    }
  }
}

run "setup_kms_copy" {
  state_key = "kms-copy"

  module {
    source = "../../../security/kms"
  }

  providers = { aws = aws.oregon }

  variables {
    name                    = "copy"
    deletion_window_in_days = 7
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "./tests/sandbox/secret"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "defaults" {

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
  }

  assert {
    condition     = startswith(output.resource_id, "db-") && output.port == 5432 && endswith(output.endpoint, ".us-east-1.rds.amazonaws.com")
    error_message = "AWS must make the database with its address."
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted && aws_db_instance.this.kms_key_id == run.setup_kms.arn && aws_db_instance.this.iops == 3000 && aws_db_instance.this.performance_insights_enabled
    error_message = "AWS must use your key, the free IOPS and the free performance data."
  }
}

run "no_change" {
  command = plan

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
  }

  assert {
    condition     = aws_db_instance.this.resource_id == run.defaults.resource_id && aws_db_instance.this.max_allocated_storage == 40
    error_message = "A second plan must not change the database."
  }
}

run "refuses_new_name" {
  command = plan

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
    name               = "other"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_new_key" {
  command = plan

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = null
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
    encryption         = "aws_key"
  }

  expect_failures = [aws_db_instance.this]
}

run "everything_on" {

  variables {
    subnet_ids          = run.setup_vpc.subnet_ids["database"]
    security_group_ids  = [run.setup_security_group.id]
    kms_key_arn         = run.setup_kms.arn
    master_user         = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name       = "orders"
    iam_users           = ["app"]
    parameters          = { log_min_duration_statement = "1000", max_connections = "100" }
    replicas            = { reports = { deletion_protection = false } }
    enhanced_monitoring = { interval_seconds = 60 }
    logs                = { create = true, types = ["iam-db-auth-error", "postgresql", "upgrade"] }
    alarms              = { create = true, thresholds = { connections = 50, memory = 100000000 } }
    backup_copy         = { region = "us-west-2", kms_key_arn = run.setup_kms_copy.arn, retention_days = 1 }
  }

  assert {
    condition     = output.resource_id == run.defaults.resource_id
    error_message = "All changes must keep the database."
  }

  assert {
    condition     = length(output.alarm_arns) == 17 && startswith(output.backup_copy_arn, "arn:aws:rds:us-west-2:")
    error_message = "AWS must accept the alarms and the copy of the backups."
  }

  assert {
    condition     = length(jsondecode(output.connect_policy_json).Statement[0].Resource) == 2 && startswith(aws_db_instance.replica["reports"].resource_id, "db-")
    error_message = "The replica must exist and be in the policy."
  }
}

run "back_again" {

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
  }

  assert {
    condition     = output.resource_id == run.defaults.resource_id && length(output.alarm_arns) == 0 && length(output.replica_endpoints) == 0
    error_message = "Going back must keep the database and remove the rest."
  }
}

run "with_proxy" {

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
    iam_users          = ["app"]
    proxy              = {}
  }

  assert {
    condition     = startswith(output.proxy.resource_id, "prx-") && startswith(output.proxy.endpoint, "rds-sbx-dev-it.proxy-") && output.proxy.port == 5432 && output.resource_id == run.defaults.resource_id
    error_message = "AWS must put a proxy in front of the running database."
  }
}

run "without_proxy" {

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    database_name      = "orders"
  }

  assert {
    condition     = output.proxy == null && output.resource_id == run.defaults.resource_id
    error_message = "Without proxy the database must stay."
  }
}

run "restore" {
  state_key = "restore"

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    name               = "restored"
    restore            = { source_instance = run.defaults.id }
  }

  assert {
    condition     = output.resource_id != run.defaults.resource_id && aws_db_instance.this.username == "dbadmin" && aws_db_instance.this.kms_key_id == run.setup_kms.arn
    error_message = "The restored database must have the user and the key of its source."
  }
}

run "restore_second_apply" {
  state_key = "restore"

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    name               = "restored"
    restore            = { source_instance = run.defaults.id }
  }

  assert {
    condition     = aws_db_instance.this.performance_insights_enabled && aws_db_instance.this.backup_retention_period == 1
    error_message = "The second apply must set what the restore left out."
  }
}

run "mysql_with_audit" {
  state_key = "mysql"

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    name               = "mysql"
    engine             = "mysql"
    engine_version     = "8.4"
    logs               = { create = true, types = ["audit", "error", "general", "slowquery"] }
  }

  assert {
    condition     = startswith(aws_db_instance.this.option_group_name, "rds-sbx-dev-mysql-mysql-8-4-") && output.port == 3306 && !aws_db_instance.this.performance_insights_enabled
    error_message = "AWS must accept the audit plugin and the parameters of the logs."
  }
}

run "mysql_without_audit" {
  state_key = "mysql"

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    kms_key_arn        = run.setup_kms.arn
    master_user        = { name = "dbadmin", secret_arn = run.setup_secret.arn }
    name               = "mysql"
    engine             = "mysql"
    engine_version     = "8.4"
  }

  assert {
    condition     = length(aws_db_option_group.this[0].option) == 0 && aws_db_instance.this.option_group_name == aws_db_option_group.this[0].name && aws_db_instance.this.resource_id == run.mysql_with_audit.resource_id
    error_message = "Turning the audit log off must keep the database and its option group."
  }
}
