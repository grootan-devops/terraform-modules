variables {
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine             = "postgres"
  target             = { type = "instance", id = "shop-prod-orders", resource_id = "db-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
  iam_users          = ["orders_app"]
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_state      = "Enabled"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-abcdefghijkl.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_proxy_endpoint" {
    defaults = { endpoint = "mocked.endpoint.proxy-abcdefghijkl.us-east-1.rds.amazonaws.com" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/rds/proxy/shop-prod-orders" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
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

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_db_proxy" {
    defaults = { arn = "arn:aws-cn:rds:cn-north-1:111122223333:db-proxy:prx-0123456789abcdef0" }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_db_proxy.this.name == "shop-prod-orders" && aws_db_proxy.this.engine_family == "POSTGRESQL" && aws_db_proxy.this.require_tls && !aws_db_proxy.this.debug_logging && aws_db_proxy.this.idle_client_timeout == 1800
    error_message = "The proxy must have the base name, need TLS and never log SQL text."
  }

  assert {
    condition     = aws_db_proxy.this.default_auth_scheme == "IAM_AUTH" && length(aws_db_proxy.this.auth) == 0
    error_message = "With iam_users the proxy must use IAM on both sides and no secret."
  }

  assert {
    condition     = aws_db_proxy.this.vpc_subnet_ids == toset(["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]) && aws_db_proxy.this.vpc_security_group_ids == toset(["sg-0a1b2c3d4e5f60001"]) && aws_db_proxy.this.endpoint_network_type == "IPV4" && aws_db_proxy.this.target_connection_network_type == "IPV4"
    error_message = "The proxy must be in your subnets and groups, with IPv4."
  }

  assert {
    condition     = aws_db_proxy.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" })
    error_message = "The proxy must have the governance tags."
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.db_proxy_name == "shop-prod-orders" && aws_db_proxy_default_target_group.this.connection_pool_config[0].max_connections_percent == 100 && aws_db_proxy_default_target_group.this.connection_pool_config[0].max_idle_connections_percent == 50 && aws_db_proxy_default_target_group.this.connection_pool_config[0].connection_borrow_timeout == 120
    error_message = "The pool must have the defaults of AWS."
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == null && aws_db_proxy_default_target_group.this.connection_pool_config[0].session_pinning_filters == null
    error_message = "No SQL and no filter by default."
  }

  assert {
    condition     = aws_db_proxy_target.this.db_instance_identifier == "shop-prod-orders" && aws_db_proxy_target.this.db_cluster_identifier == null && aws_db_proxy_target.this.db_proxy_name == "shop-prod-orders"
    error_message = "The instance must be the target."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-orders-rds-proxy-login-us-east-1" && aws_db_proxy.this.role_arn == "arn:aws:iam::111122223333:role/mocked" && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The proxy must use the role of the module."
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([{
      Sid      = "LogInWithIam"
      Effect   = "Allow"
      Action   = ["rds-db:connect"]
      Resource = ["arn:aws:rds-db:us-east-1:111122223333:dbuser:db-ABCDEFGHIJKLMNOPQRSTUVWXYZ/orders_app"]
    }])
    error_message = "The role may only log in as this user to this database."
  }

  assert {
    condition     = module.log_group.name == "/aws/rds/proxy/shop-prod-orders"
    error_message = "The log group must exist with the name that the proxy uses."
  }

  assert {
    condition     = length(aws_db_proxy_endpoint.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0 && length(output.endpoints) == 0
    error_message = "No endpoints, alarms or alerts by default."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0" && output.resource_id == "prx-0123456789abcdef0" && output.port == 5432 && output.endpoint == "shop-prod-orders.proxy-abcdefghijkl.us-east-1.rds.amazonaws.com"
    error_message = "The outputs must name the proxy."
  }

  assert {
    condition = jsondecode(output.connect_policy_json) == {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "LogInToProxy"
        Effect   = "Allow"
        Action   = ["rds-db:connect"]
        Resource = ["arn:aws:rds-db:us-east-1:111122223333:dbuser:prx-0123456789abcdef0/orders_app"]
      }]
    } && output.user_connect_policy_json == tomap({ orders_app = output.connect_policy_json })
    error_message = "The policy must name the proxy, not the database, and this user only."
  }
}

run "nulls" {
  command = apply

  variables {
    proxy_name                  = null
    tags                        = null
    secrets                     = null
    role                        = null
    managed_policy_arns         = null
    permissions_boundary_arn    = null
    network_type                = null
    endpoints                   = null
    pool                        = null
    idle_client_timeout_seconds = null
    logs                        = null
    encryption                  = null
    alarms                      = null
    alerts                      = null
  }

  assert {
    condition     = aws_db_proxy.this.name == "shop-prod-orders" && aws_db_proxy.this.idle_client_timeout == 1800 && length(module.role) == 1 && module.log_group.name == "/aws/rds/proxy/shop-prod-orders" && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    engine       = "aurora-postgresql"
    target       = { type = "cluster", id = "shop-prod-orders", resource_id = null }
    iam_users    = []
    secrets      = { orders_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-AbCdEf", kms_key_arn = null, iam_login = null } }
    network_type = { endpoint = null, database = null }
    endpoints    = { reader = { role = null, subnet_ids = null, security_group_ids = null } }
    pool         = { max_connections_percent = null, max_idle_connections_percent = null, borrow_timeout_seconds = null, init_query = null, ignore_set_statements = null }
    logs         = { retention_days = null }
    alarms       = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts       = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = null, enabled = null } }
  }

  assert {
    condition     = one(aws_db_proxy.this.auth).iam_auth == "REQUIRED" && aws_db_proxy_endpoint.this["reader"].target_role == "READ_ONLY" && aws_cloudwatch_event_rule.alert["team"].state == "ENABLED" && module.log_group.name == "/aws/rds/proxy/shop-prod-orders"
    error_message = "null fields must use the defaults."
  }

  assert {
    condition     = aws_db_proxy_target.this.db_cluster_identifier == "shop-prod-orders" && aws_db_proxy_target.this.db_instance_identifier == null
    error_message = "The cluster must be the target."
  }
}

run "secrets" {
  command = apply

  variables {
    engine    = "mysql"
    target    = { type = "instance", id = "shop-prod-orders" }
    iam_users = []
    secrets = {
      orders_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-app-AbCdEf", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
      batch      = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-batch-AbCdEf", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", iam_login = false }
    }
  }

  assert {
    condition     = aws_db_proxy.this.engine_family == "MYSQL" && aws_db_proxy.this.default_auth_scheme == "NONE" && output.port == 3306 && length(aws_db_proxy.this.auth) == 2
    error_message = "Without iam_users the proxy logs in with the secrets."
  }

  assert {
    condition     = one([for login in aws_db_proxy.this.auth : login if login.description == "Database user batch"]).client_password_auth_type == "MYSQL_CACHING_SHA2_PASSWORD" && one([for login in aws_db_proxy.this.auth : login if login.description == "Database user batch"]).iam_auth == "DISABLED"
    error_message = "A password user must use the strongest kind of password login."
  }

  assert {
    condition     = one([for login in aws_db_proxy.this.auth : login if login.description == "Database user orders_app"]).iam_auth == "REQUIRED" && one([for login in aws_db_proxy.this.auth : login if login.description == "Database user orders_app"]).auth_scheme == "SECRETS" && one([for login in aws_db_proxy.this.auth : login if login.description == "Database user orders_app"]).secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-app-AbCdEf"
    error_message = "IAM login to the proxy must be on by default for a user with a secret."
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([
      {
        Sid      = "ReadSecrets"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-batch-AbCdEf", "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-app-AbCdEf"]
      },
      {
        Sid       = "DecryptSecrets"
        Effect    = "Allow"
        Action    = ["kms:Decrypt"]
        Resource  = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
        Condition = { StringEquals = { "kms:ViaService" = "secretsmanager.us-east-1.amazonaws.com" } }
      },
    ])
    error_message = "The role may read only these secrets, and use their key only through Secrets Manager."
  }

  assert {
    condition     = join(",", keys(output.user_connect_policy_json)) == join(",", ["orders_app"]) && one(jsondecode(output.connect_policy_json).Statement[0].Resource) == "arn:aws:rds-db:us-east-1:111122223333:dbuser:prx-0123456789abcdef0/orders_app"
    error_message = "Only the user with IAM login belongs in the policy for apps."
  }
}

run "password_only" {
  command = apply

  variables {
    target    = { type = "instance", id = "shop-prod-orders" }
    iam_users = []
    secrets   = { batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-batch-AbCdEf", iam_login = false } }
  }

  assert {
    condition     = one(aws_db_proxy.this.auth).client_password_auth_type == "POSTGRES_SCRAM_SHA_256" && length(local.role_statements) == 1 && output.connect_policy_json == null && length(output.user_connect_policy_json) == 0
    error_message = "PostgreSQL uses SCRAM, a secret with the key of AWS needs no right on a key, and there is no IAM policy."
  }
}

run "both_ways" {
  command   = apply
  state_key = "options"

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
    iam_users = ["orders_app", "reports"]
    secrets   = { batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-batch-AbCdEf" } }

    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"

    endpoints = {
      reader  = {}
      writer  = { role = "read_write" }
      reports = { subnet_ids = ["subnet-0b1b2c3d4e5f60001", "subnet-0b1b2c3d4e5f60002"], security_group_ids = ["sg-0b1b2c3d4e5f60001"] }
    }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      thresholds    = { availability = 95, borrow_latency = 500, client_connections = 2000, connect_failures = 1, connections = 80, login_failures = 5, pinned = 40 }
    }

    alerts = {
      team   = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" }
      audit  = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-audit", events = ["changed"] }
      paused = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-audit", enabled = false }
    }
  }

  assert {
    condition     = aws_db_proxy.this.default_auth_scheme == "IAM_AUTH" && length(aws_db_proxy.this.auth) == 1 && [for statement in local.role_statements : statement.Sid] == ["ReadSecrets", "LogInWithIam"]
    error_message = "Users with IAM and users with a secret must work together."
  }

  assert {
    condition     = local.role_statements[1].Resource == ["arn:aws:rds-db:us-east-1:111122223333:dbuser:cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ/orders_app", "arn:aws:rds-db:us-east-1:111122223333:dbuser:cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ/reports"] && join(",", keys(output.user_connect_policy_json)) == join(",", ["batch", "orders_app", "reports"])
    error_message = "The role must name each IAM user of the cluster."
  }

  assert {
    condition     = { for label, endpoint in aws_db_proxy_endpoint.this : label => [endpoint.db_proxy_endpoint_name, endpoint.target_role] } == { reader = ["shop-prod-orders-reader", "READ_ONLY"], writer = ["shop-prod-orders-writer", "READ_WRITE"], reports = ["shop-prod-orders-reports", "READ_ONLY"] }
    error_message = "Each endpoint must have its name and role, read only by default."
  }

  assert {
    condition     = aws_db_proxy_endpoint.this["reader"].vpc_subnet_ids == aws_db_proxy.this.vpc_subnet_ids && aws_db_proxy_endpoint.this["reader"].vpc_security_group_ids == aws_db_proxy.this.vpc_security_group_ids && aws_db_proxy_endpoint.this["reports"].vpc_subnet_ids == toset(["subnet-0b1b2c3d4e5f60001", "subnet-0b1b2c3d4e5f60002"]) && aws_db_proxy_endpoint.this["reports"].vpc_security_group_ids == toset(["sg-0b1b2c3d4e5f60001"]) && aws_db_proxy_endpoint.this["reports"].tags["Name"] == "shop-prod-orders-reports"
    error_message = "An endpoint must use its own network, or that of the proxy."
  }

  assert {
    condition     = join(",", keys(output.endpoints)) == join(",", ["reader", "reports", "writer"]) && output.endpoints["reader"] == "mocked.endpoint.proxy-abcdefghijkl.us-east-1.rds.amazonaws.com"
    error_message = "Each endpoint must have an output."
  }

  assert {
    condition = {
      for key, alarm in local.alarms : key => [alarm.metric_name, alarm.statistic, alarm.comparison_operator, alarm.threshold, alarm.period, alarm.evaluation_periods] if alarm.metric_name != null
      } == {
      borrow_latency     = ["DatabaseConnectionsBorrowLatency", "Average", "GreaterThanThreshold", 500000, 60, 5]
      client_connections = ["ClientConnections", "Sum", "GreaterThanThreshold", 2000, 60, 5]
      connect_failures   = ["DatabaseConnectionsSetupFailed", "Sum", "GreaterThanThreshold", 1, 300, 2]
      login_failures     = ["ClientConnectionsSetupFailedAuth", "Sum", "GreaterThanThreshold", 5, 300, 2]
    }
    error_message = "Each alarm must use its metric, and milliseconds must become microseconds."
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => [alarm.threshold, alarm.metric_queries["ratio"].expression, alarm.metric_queries["used"].metric_name, alarm.metric_queries["allowed"].metric_name] if contains(["connections", "pinned"], key) } == { connections = [80, "100 * used / allowed", "DatabaseConnections", "MaxDatabaseConnectionsAllowed"], pinned = [40, "100 * used / allowed", "DatabaseConnectionsCurrentlySessionPinned", "MaxDatabaseConnectionsAllowed"] }
    error_message = "Two alarms must compare with the allowed connections."
  }

  assert {
    condition     = local.alarms["availability"].comparison_operator == "LessThanThreshold" && local.alarms["availability"].threshold == 95 && local.alarms["availability"].metric_queries["availability"].period == 60 && local.alarms["availability"].metric_queries["availability"].expression == "SELECT AVG(AvailabilityPercentage) FROM SCHEMA(\"AWS/RDS\", ProxyName, TargetGroup, TargetRole) WHERE ProxyName = 'shop-prod-orders' AND TargetRole != 'READ_ONLY' AND TargetRole != 'READONLY'" && jsonencode(local.alarms["borrow_latency"].dimensions) == jsonencode({ ProxyName = "shop-prod-orders" }) && toset(keys(output.alarm_arns)) == toset(["availability", "borrow_latency", "client_connections", "connect_failures", "connections", "login_failures", "pinned"])
    error_message = "Every alarm must name this proxy."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == {
      source        = ["aws.rds"]
      "detail-type" = ["RDS DB Proxy Event"]
      detail = {
        EventID = ["RDS-EVENT-0205", "RDS-EVENT-0208", "RDS-EVENT-0214", "RDS-EVENT-0215", "RDS-EVENT-0243", "RDS-EVENT-0275"]
        "$or" = [
          { SourceArn = ["arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0", "arn:aws:rds:us-east-1:111122223333:db-proxy:shop-prod-orders"] },
          { SourceIdentifier = ["shop-prod-orders", "shop-prod-orders-reader", "shop-prod-orders-reports", "shop-prod-orders-writer"] },
        ]
      }
    }
    error_message = "The rule must match only events of this proxy and its endpoints."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["audit"].event_pattern).detail.EventID == ["RDS-EVENT-0204", "RDS-EVENT-0207", "RDS-EVENT-0213"] && aws_cloudwatch_event_rule.alert["paused"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["team"].name == "shop-prod-orders-rds-proxy-team" && aws_cloudwatch_event_rule.alert["team"].event_bus_name == "default"
    error_message = "Each alert must have its events and state."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["audit"].arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-audit" && aws_cloudwatch_event_target.alert["audit"].rule == "shop-prod-orders-rds-proxy-audit"
    error_message = "Each alert must go to its topic."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  variables {
    engine = "aurora-postgresql"
    target = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
  }

  assert {
    condition     = aws_db_proxy.this.arn == run.both_ways.arn && length(aws_db_proxy_endpoint.this) == 0 && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0 && length(aws_db_proxy.this.auth) == 0
    error_message = "Turning the options off must keep the proxy and remove the rest."
  }
}

run "other_database" {
  command   = apply
  state_key = "options"

  variables {
    target = { type = "instance", id = "shop-prod-new", resource_id = "db-NEWABCDEFGHIJKLMNOPQRSTUV" }
  }

  assert {
    condition     = aws_db_proxy.this.arn == run.both_ways.arn && aws_db_proxy_target.this.db_instance_identifier == "shop-prod-new"
    error_message = "Another database must keep the proxy and its address."
  }
}

run "aurora_mysql" {
  command = apply

  variables {
    engine = "aurora-mysql"
    target = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ" }
    pool   = { ignore_set_statements = true }
  }

  assert {
    condition     = aws_db_proxy.this.engine_family == "MYSQL" && output.port == 3306
    error_message = "Aurora MySQL must use the MySQL protocol."
  }
}

run "mariadb" {
  command   = apply
  state_key = "mariadb"

  variables {
    engine    = "mariadb"
    iam_users = ["app"]
    secrets   = { batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-batch-AbCdEf", iam_login = false } }
    pool      = { ignore_set_statements = true }
  }

  assert {
    condition     = aws_db_proxy.this.engine_family == "MYSQL" && output.port == 3306 && aws_db_proxy.this.default_auth_scheme == "IAM_AUTH" && one(aws_db_proxy.this.auth).client_password_auth_type == "MYSQL_NATIVE_PASSWORD" && aws_db_proxy_default_target_group.this.connection_pool_config[0].max_connections_percent == 100
    error_message = "MariaDB must use the MySQL protocol, and the only password login that AWS has for it."
  }
}

run "sqlserver" {
  command   = apply
  state_key = "sqlserver"

  variables {
    engine    = "sqlserver"
    target    = { type = "instance", id = "shop-prod-orders" }
    iam_users = []
    secrets = {
      app   = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-app-AbCdEf" }
      batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-batch-AbCdEf", iam_login = false }
    }
  }

  assert {
    condition     = aws_db_proxy.this.engine_family == "SQLSERVER" && output.port == 1433 && aws_db_proxy.this.default_auth_scheme == "NONE" && aws_db_proxy.this.require_tls
    error_message = "SQL Server must use its own protocol and port, and secrets to log in."
  }

  assert {
    condition     = { for login in aws_db_proxy.this.auth : login.description => login.iam_auth } == { "Database user app" = "REQUIRED", "Database user batch" = "DISABLED" } && one([for login in aws_db_proxy.this.auth : login if login.iam_auth == "DISABLED"]).client_password_auth_type == "SQL_SERVER_AUTHENTICATION"
    error_message = "Apps must log in to the proxy with IAM, or with the login of SQL Server."
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].max_connections_percent == 10 && aws_db_proxy_default_target_group.this.connection_pool_config[0].max_idle_connections_percent == 5
    error_message = "SQL Server must have the smaller pool of AWS."
  }
}

run "sqlserver_edition" {
  command   = apply
  state_key = "sqlserver"

  variables {
    engine    = "sqlserver-se"
    target    = { type = "instance", id = "shop-prod-orders" }
    iam_users = []
    secrets   = { app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-app-AbCdEf" } }
    pool      = { max_connections_percent = 40, init_query = "SET LOCK_TIMEOUT 5000" }
  }

  assert {
    condition     = output.arn == run.sqlserver.arn && aws_db_proxy.this.engine_family == "SQLSERVER" && aws_db_proxy_default_target_group.this.connection_pool_config[0].max_connections_percent == 40 && aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == "SET LOCK_TIMEOUT 5000"
    error_message = "The word of the database module must work, with an own pool."
  }
}

run "disabled_alarms" {
  command = apply

  variables {
    alarms = { create = true, disabled = ["login_failures", "pinned"], thresholds = { pinned = 10 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["availability", "connect_failures", "connections"])
    error_message = "disabled must win, and alarms without a default need a threshold."
  }
}

run "names" {
  command = apply

  variables {
    name       = "orders-and-customers-and-everything-else-that-has-a-very-long-name"
    proxy_name = "a23456789012345678901234567890123456789012345678901234567890123"
    tags       = { Team = "orders", Name = "wrong" }
  }

  assert {
    condition     = aws_db_proxy.this.name == "a23456789012345678901234567890123456789012345678901234567890123" && module.log_group.name == "/aws/rds/proxy/a23456789012345678901234567890123456789012345678901234567890123"
    error_message = "proxy_name with 63 characters must reach the proxy and its log group."
  }

  assert {
    condition     = aws_db_proxy.this.tags["Team"] == "orders" && aws_db_proxy.this.tags["Name"] == "shop-prod-orders-and-customers-and-everything-else-that-has-a-very-long-name"
    error_message = "The governance tags must win."
  }
}

run "own_role" {
  command = apply

  variables {
    role   = { arn = "arn:aws:iam::111122223333:role/orders-proxy" }
    target = { type = "instance", id = "shop-prod-orders" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_db_proxy.this.role_arn == "arn:aws:iam::111122223333:role/orders-proxy"
    error_message = "An own role must replace the role of the module, and needs no resource_id."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    logs        = { retention_days = 3653 }
  }

  assert {
    condition     = module.log_group.kms_key_arn == null
    error_message = "The log group must work with the key of AWS."
  }
}

run "lowest_values" {
  command = apply

  variables {
    engine                      = "mysql"
    pool                        = { max_connections_percent = 1, borrow_timeout_seconds = 0, init_query = "SET time_zone = '+00:00'", ignore_set_statements = true }
    idle_client_timeout_seconds = 60
    network_type                = { endpoint = "dual" }
    logs                        = { retention_days = 1 }
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].max_idle_connections_percent == 0 && aws_db_proxy_default_target_group.this.connection_pool_config[0].connection_borrow_timeout == 0 && aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == "SET time_zone = '+00:00'" && aws_db_proxy_default_target_group.this.connection_pool_config[0].session_pinning_filters == toset(["EXCLUDE_VARIABLE_SETS"])
    error_message = "The lowest pool values must reach AWS."
  }

  assert {
    condition     = aws_db_proxy.this.idle_client_timeout == 60 && aws_db_proxy.this.endpoint_network_type == "DUAL" && aws_db_proxy.this.target_connection_network_type == "IPV4"
    error_message = "60 seconds and dual must work."
  }
}

run "pool_on" {
  command   = apply
  state_key = "pool"

  variables {
    engine = "mysql"
    pool   = { init_query = "SET time_zone = '+00:00'", ignore_set_statements = true }
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == "SET time_zone = '+00:00'"
    error_message = "The SQL must reach the pool."
  }
}

run "pool_neutral" {
  command   = apply
  state_key = "pool"

  variables {
    engine = "mysql"
    pool   = { init_query = "SELECT 1" }
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == "SELECT 1" && aws_db_proxy_default_target_group.this.connection_pool_config[0].session_pinning_filters == null
    error_message = "A neutral query must replace the old one."
  }
}

run "highest_values" {
  command = apply

  variables {
    pool                        = { max_connections_percent = 100, max_idle_connections_percent = 100, borrow_timeout_seconds = 300 }
    idle_client_timeout_seconds = 28800
    network_type                = { endpoint = "ipv6", database = "ipv6" }
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].max_idle_connections_percent == 100 && aws_db_proxy_default_target_group.this.connection_pool_config[0].connection_borrow_timeout == 300 && aws_db_proxy.this.idle_client_timeout == 28800 && aws_db_proxy.this.endpoint_network_type == "IPV6" && aws_db_proxy.this.target_connection_network_type == "IPV6"
    error_message = "The highest values must reach AWS."
  }
}

run "china" {
  command = apply

  providers = { aws = aws.china }

  variables {
    secrets     = { batch = { arn = "arn:aws-cn:secretsmanager:cn-north-1:111122223333:secret:shop-prod-orders-batch-AbCdEf", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = local.role_statements[1].Condition.StringEquals["kms:ViaService"] == "secretsmanager.cn-north-1.amazonaws.com.cn" && local.role_statements[2].Resource == ["arn:aws-cn:rds-db:cn-north-1:111122223333:dbuser:db-ABCDEFGHIJKLMNOPQRSTUVWXYZ/orders_app"]
    error_message = "The policies must use the partition of the provider."
  }
}

run "bad_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "bad_name_too_long" {
  command = plan

  variables {
    name       = "a2345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890"
    proxy_name = "orders"
  }

  expect_failures = [var.name]
}

run "bad_proxy_name_too_long" {
  command = plan

  variables {
    name = "a234567890123456789012345678901234567890123456789012345678901234"
  }

  expect_failures = [var.proxy_name]
}

run "bad_proxy_name_format" {
  command = plan

  variables {
    proxy_name = "orders--proxy"
  }

  expect_failures = [var.proxy_name]
}

run "bad_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "key${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:team" = "orders" }
  }

  expect_failures = [var.tags]
}

run "bad_engine" {
  command = plan

  variables {
    engine = "oracle-ee"
  }

  expect_failures = [var.engine]
}

run "bad_target_type" {
  command = plan

  variables {
    target = { type = "db", id = "shop-prod-orders", resource_id = "db-ABC" }
  }

  expect_failures = [var.target]
}

run "bad_target_arn" {
  command = plan

  variables {
    target = { type = "instance", id = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders", resource_id = "db-ABC" }
  }

  expect_failures = [var.target]
}

run "bad_target_resource_id_of_other_type" {
  command = plan

  variables {
    engine = "aurora-postgresql"
    target = { type = "cluster", id = "shop-prod-orders", resource_id = "db-ABC" }
  }

  expect_failures = [var.target]
}

run "bad_target_without_resource_id" {
  command = plan

  variables {
    target = { type = "instance", id = "shop-prod-orders" }
  }

  expect_failures = [var.target]
}

run "bad_target_with_needless_resource_id" {
  command = plan

  variables {
    iam_users = []
    secrets   = { batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf" } }
  }

  expect_failures = [var.target]
}

run "bad_iam_user_star" {
  command = plan

  variables {
    iam_users = ["*"]
  }

  expect_failures = [var.iam_users]
}

run "bad_iam_user_of_aws" {
  command = plan

  variables {
    iam_users = ["rdsproxyadmin"]
  }

  expect_failures = [var.iam_users]
}

run "bad_user_twice" {
  command = plan

  variables {
    secrets = { orders_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf" } }
  }

  expect_failures = [var.secrets]
}

run "bad_no_user" {
  command = plan

  variables {
    iam_users = []
    target    = { type = "instance", id = "shop-prod-orders" }
  }

  expect_failures = [var.secrets]
}

run "bad_too_many_secrets" {
  command = plan

  variables {
    secrets = { for number in range(201) : "user${number}" => { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:user${number}-AbCdEf" } }
  }

  expect_failures = [var.secrets]
}

run "bad_secret_user" {
  command = plan

  variables {
    secrets = { "batch user" = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf" } }
  }

  expect_failures = [var.secrets]
}

run "bad_secret_name_only" {
  command = plan

  variables {
    secrets = { batch = { arn = "batch" } }
  }

  expect_failures = [var.secrets]
}

run "bad_secret_key_alias" {
  command = plan

  variables {
    secrets = { batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf", kms_key_arn = "alias/orders" } }
  }

  expect_failures = [var.secrets]
}

run "bad_secret_twice" {
  command = plan

  variables {
    secrets = { batch = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf" }, other = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf" } }
  }

  expect_failures = [var.secrets]
}

run "bad_secret_in_other_region" {
  command = plan

  variables {
    secrets = { batch = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:batch-AbCdEf" } }
  }

  expect_failures = [aws_db_proxy.this]
}

run "bad_secret_in_other_partition" {
  command = plan

  variables {
    secrets = { batch = { arn = "arn:aws-cn:secretsmanager:us-east-1:111122223333:secret:batch-AbCdEf" } }
  }

  expect_failures = [aws_db_proxy.this]
}

run "bad_role" {
  command = plan

  variables {
    target = { type = "instance", id = "shop-prod-orders" }
    role   = { arn = "orders-proxy" }
  }

  expect_failures = [var.role]
}

run "bad_role_with_policies" {
  command = plan

  variables {
    target              = { type = "instance", id = "shop-prod-orders" }
    role                = { arn = "arn:aws:iam::111122223333:role/orders-proxy" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/company-baseline"]
  }

  expect_failures = [var.role]
}

run "bad_role_with_boundary" {
  command = plan

  variables {
    target                   = { type = "instance", id = "shop-prod-orders" }
    role                     = { arn = "arn:aws:iam::111122223333:role/orders-proxy" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
  }

  expect_failures = [var.role]
}

run "bad_managed_policy_arns" {
  command = plan

  variables {
    managed_policy_arns = ["company-baseline"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "bad_permissions_boundary_arn" {
  command = plan

  variables {
    permissions_boundary_arn = "company-boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "bad_one_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "bad_subnet_twice" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "bad_subnet_format" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "private"]
  }

  expect_failures = [var.subnet_ids]
}

run "bad_no_security_group" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "bad_security_group_format" {
  command = plan

  variables {
    security_group_ids = ["default"]
  }

  expect_failures = [var.security_group_ids]
}

run "bad_too_many_security_groups" {
  command = plan

  variables {
    security_group_ids = [for number in range(6) : "sg-0a1b2c3d4e5f6000${number}"]
  }

  expect_failures = [var.security_group_ids]
}

run "bad_network_type" {
  command = plan

  variables {
    network_type = { endpoint = "dualstack" }
  }

  expect_failures = [var.network_type]
}

run "bad_network_type_database" {
  command = plan

  variables {
    network_type = { database = "dual" }
  }

  expect_failures = [var.network_type]
}

run "bad_network_type_ipv6_only_for_apps" {
  command = plan

  variables {
    network_type = { endpoint = "ipv6" }
  }

  expect_failures = [var.network_type]
}

run "bad_endpoint_for_instance" {
  command = plan

  variables {
    endpoints = { reader = {} }
  }

  expect_failures = [var.endpoints]
}

run "bad_endpoint_label" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { Reader = {} }
  }

  expect_failures = [var.endpoints]
}

run "bad_endpoint_name_too_long" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { a23456789012345678901234567890123456789012345678 = {} }
  }

  expect_failures = [var.endpoints]
}

run "bad_too_many_endpoints" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { for number in range(21) : "reader${number}" => {} }
  }

  expect_failures = [var.endpoints]
}

run "bad_endpoint_role" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { reader = { role = "reader" } }
  }

  expect_failures = [var.endpoints]
}

run "bad_endpoint_without_group" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { reader = { subnet_ids = ["subnet-0b1b2c3d4e5f60001", "subnet-0b1b2c3d4e5f60002"] } }
  }

  expect_failures = [var.endpoints]
}

run "bad_endpoint_one_subnet" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { reader = { subnet_ids = ["subnet-0b1b2c3d4e5f60001"], security_group_ids = ["sg-0b1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.endpoints]
}

run "bad_endpoint_group_format" {
  command = plan

  variables {
    engine    = "aurora-postgresql"
    target    = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
    endpoints = { reader = { subnet_ids = ["subnet-0b1b2c3d4e5f60001", "subnet-0b1b2c3d4e5f60002"], security_group_ids = ["default"] } }
  }

  expect_failures = [var.endpoints]
}

run "bad_pool_connections_zero" {
  command = plan

  variables {
    pool = { max_connections_percent = 0 }
  }

  expect_failures = [var.pool]
}

run "bad_pool_idle_above_connections" {
  command = plan

  variables {
    pool = { max_connections_percent = 50, max_idle_connections_percent = 51 }
  }

  expect_failures = [var.pool]
}

run "bad_pool_borrow_timeout" {
  command = plan

  variables {
    pool = { borrow_timeout_seconds = 301 }
  }

  expect_failures = [var.pool]
}

run "bad_pool_empty_query" {
  command = plan

  variables {
    pool = { init_query = " " }
  }

  expect_failures = [var.pool]
}

run "bad_pool_filter_for_postgres" {
  command = plan

  variables {
    pool = { ignore_set_statements = true }
  }

  expect_failures = [var.pool]
}

run "bad_idle_too_short" {
  command = plan

  variables {
    idle_client_timeout_seconds = 59
  }

  expect_failures = [var.idle_client_timeout_seconds]
}

run "bad_idle_too_long" {
  command = plan

  variables {
    idle_client_timeout_seconds = 28801
  }

  expect_failures = [var.idle_client_timeout_seconds]
}

run "bad_log_retention" {
  command = plan

  variables {
    logs = { retention_days = 2 }
  }

  expect_failures = [var.logs]
}

run "bad_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "bad_kms_key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_kms_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_kms_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_resource_id_with_own_role" {
  command = plan

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/orders-proxy" }
  }

  expect_failures = [var.target]
}

run "bad_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_percent" {
  command = plan

  variables {
    alarms = { thresholds = { connections = 101 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alert_label" {
  command = plan

  variables {
    alerts = { Team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_name_too_long" {
  command = plan

  variables {
    alerts = { a23456789012345678901234567890123456789012345 = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_fifo_topic" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["created"] } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_no_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "bad_target_type_for_aurora" {
  command = plan

  variables {
    engine = "aurora-postgresql"
  }

  expect_failures = [var.target]
}

run "bad_target_type_for_rds" {
  command = plan

  variables {
    target = { type = "cluster", id = "shop-prod-orders", resource_id = "cluster-ABC" }
  }

  expect_failures = [var.target]
}

run "bad_db2" {
  command = plan

  variables {
    engine = "db2-se"
  }

  expect_failures = [var.engine]
}

run "bad_rds_custom" {
  command = plan

  variables {
    engine = "custom-sqlserver-se"
  }

  expect_failures = [var.engine]
}

run "bad_iam_users_for_sqlserver" {
  command = plan

  variables {
    engine = "sqlserver"
  }

  expect_failures = [var.iam_users]
}

run "bad_cluster_for_sqlserver" {
  command = plan

  variables {
    engine    = "sqlserver"
    target    = { type = "cluster", id = "shop-prod-orders" }
    iam_users = []
    secrets   = { app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:app-AbCdEf" } }
  }

  expect_failures = [var.target]
}

run "bad_pool_filter_for_sqlserver" {
  command = plan

  variables {
    engine    = "sqlserver"
    target    = { type = "instance", id = "shop-prod-orders" }
    iam_users = []
    secrets   = { app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:app-AbCdEf" } }
    pool      = { ignore_set_statements = true }
  }

  expect_failures = [var.pool]
}

run "bad_pool_idle_for_sqlserver" {
  command = plan

  variables {
    engine    = "sqlserver"
    target    = { type = "instance", id = "shop-prod-orders" }
    iam_users = []
    secrets   = { app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:app-AbCdEf" } }
    pool      = { max_idle_connections_percent = 11 }
  }

  expect_failures = [var.pool]
}
