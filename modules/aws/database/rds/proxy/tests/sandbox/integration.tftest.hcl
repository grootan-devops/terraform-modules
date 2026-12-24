provider "aws" {
  region = "us-east-1"
}

variables {
  application = "proxy-sbx"
  environment = "dev"
  name        = "it"
  engine      = "aurora-postgresql"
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
    name        = "proxy"
    description = "RDS proxy sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { for port in [1433, 3306, 5432] : "port-${port}" => { cidr_ipv4 = "10.91.0.0/16", from_port = port } }
    egress      = { for port in [1433, 3306, 5432] : "port-${port}" => { cidr_ipv4 = "10.91.0.0/16", from_port = port } }
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "../../../security/secrets-manager"
  }

  variables {
    name                    = "user"
    encryption              = "aws_key"
    recovery_window_in_days = 0
  }
}

run "setup_database" {
  state_key = "database"

  module {
    source = "./tests/sandbox/database"
  }

  variables {
    name_prefix        = "proxy-sbx-dev-it"
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    secret_arn         = run.setup_secret.arn
  }
}

run "iam_all_the_way" {
  variables {
    target             = { type = "cluster", id = run.setup_database.cluster_id, resource_id = run.setup_database.cluster_resource_id }
    iam_users          = ["app"]
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    endpoints          = { reader = {} }
    alarms             = { create = true, thresholds = { borrow_latency = 100, client_connections = 100, pinned = 50 } }
  }

  assert {
    condition     = startswith(output.resource_id, "prx-") && aws_db_proxy.this.default_auth_scheme == "IAM_AUTH" && strcontains(output.endpoint, "proxy-sbx-dev-it.proxy-")
    error_message = "AWS must make a proxy that uses IAM on both sides. Got ${output.arn}."
  }

  assert {
    condition     = aws_db_proxy_target.this.type == "TRACKED_CLUSTER" && strcontains(output.endpoints["reader"], ".endpoint.proxy-") && length(output.alarm_arns) == 7
    error_message = "AWS must register the cluster, make the reader endpoint and accept every alarm."
  }
}

run "no_change" {
  command = plan

  variables {
    target             = { type = "cluster", id = run.setup_database.cluster_id, resource_id = run.setup_database.cluster_resource_id }
    iam_users          = ["app"]
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    endpoints          = { reader = {} }
    alarms             = { create = true, thresholds = { borrow_latency = 100, client_connections = 100, pinned = 50 } }
  }

  assert {
    condition     = output.arn == run.iam_all_the_way.arn
    error_message = "A second plan must not change the proxy."
  }
}

run "with_a_secret" {
  variables {
    target             = { type = "cluster", id = run.setup_database.cluster_id }
    secrets            = { app = { arn = run.setup_secret.arn } }
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    pool               = { max_connections_percent = 50, borrow_timeout_seconds = 10, init_query = "SET statement_timeout = '30s'" }
  }

  assert {
    condition     = output.arn == run.iam_all_the_way.arn && aws_db_proxy.this.default_auth_scheme == "NONE" && one(aws_db_proxy.this.auth).iam_auth == "REQUIRED"
    error_message = "AWS must change the login in place and accept the secret."
  }
}

run "back_again" {
  variables {
    target             = { type = "cluster", id = run.setup_database.cluster_id, resource_id = run.setup_database.cluster_resource_id }
    iam_users          = ["app"]
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    pool               = { init_query = "SELECT 1" }
  }

  assert {
    condition     = output.arn == run.iam_all_the_way.arn && aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == "SELECT 1"
    error_message = "Going back must keep the proxy, and a neutral query must replace the old one."
  }
}

run "setup_mariadb_secret" {
  state_key = "mariadb-secret"

  module {
    source = "../../../security/secrets-manager"
  }

  variables {
    name                    = "mariadb"
    encryption              = "aws_key"
    recovery_window_in_days = 0
  }
}

run "setup_mariadb" {
  state_key = "mariadb-database"

  module {
    source = "./tests/sandbox/instance"
  }

  variables {
    engine             = "mariadb"
    name_prefix        = "proxy-sbx-dev-mariadb"
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    secret_arn         = run.setup_mariadb_secret.arn
  }
}

run "mariadb" {
  state_key = "mariadb"

  variables {
    name               = "mariadb"
    engine             = "mariadb"
    target             = { type = "instance", id = run.setup_mariadb.id }
    secrets            = { app = { arn = run.setup_mariadb_secret.arn, iam_login = false } }
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    pool               = { init_query = "SELECT 1" }
  }

  assert {
    condition     = one(aws_db_proxy.this.auth).client_password_auth_type == "MYSQL_NATIVE_PASSWORD" && aws_db_proxy_target.this.type == "RDS_INSTANCE" && output.port == 3306
    error_message = "AWS must accept the engine, its password login and the pool."
  }
}

run "mariadb_with_iam" {
  state_key = "mariadb"

  variables {
    name               = "mariadb"
    engine             = "mariadb"
    target             = { type = "instance", id = run.setup_mariadb.id }
    secrets            = { app = { arn = run.setup_mariadb_secret.arn } }
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    pool               = { init_query = "SELECT 1" }
  }

  assert {
    condition     = output.arn == run.mariadb.arn && one(aws_db_proxy.this.auth).iam_auth == "REQUIRED"
    error_message = "AWS must change the login of the apps to IAM in place."
  }
}

run "setup_sqlserver_secret" {
  state_key = "sqlserver-secret"

  module {
    source = "../../../security/secrets-manager"
  }

  variables {
    name                    = "sqlserver"
    encryption              = "aws_key"
    recovery_window_in_days = 0
  }
}

run "setup_sqlserver" {
  state_key = "sqlserver-database"

  module {
    source = "./tests/sandbox/instance"
  }

  variables {
    engine             = "sqlserver-ex"
    name_prefix        = "proxy-sbx-dev-sqlserver"
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    secret_arn         = run.setup_sqlserver_secret.arn
  }
}

run "sqlserver" {
  state_key = "sqlserver"

  variables {
    name               = "sqlserver"
    engine             = "sqlserver-ex"
    target             = { type = "instance", id = run.setup_sqlserver.id }
    secrets            = { app = { arn = run.setup_sqlserver_secret.arn, iam_login = false } }
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    pool               = { init_query = "SELECT 1" }
  }

  assert {
    condition     = one(aws_db_proxy.this.auth).client_password_auth_type == "SQL_SERVER_AUTHENTICATION" && aws_db_proxy_target.this.type == "RDS_INSTANCE" && output.port == 1433
    error_message = "AWS must accept the engine, its password login and the pool."
  }
}

run "sqlserver_with_iam" {
  state_key = "sqlserver"

  variables {
    name               = "sqlserver"
    engine             = "sqlserver-ex"
    target             = { type = "instance", id = run.setup_sqlserver.id }
    secrets            = { app = { arn = run.setup_sqlserver_secret.arn } }
    subnet_ids         = run.setup_vpc.subnet_ids["database"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    pool               = { init_query = "SELECT 1" }
  }

  assert {
    condition     = output.arn == run.sqlserver.arn && one(aws_db_proxy.this.auth).iam_auth == "REQUIRED"
    error_message = "AWS must change the login of the apps to IAM in place."
  }
}
