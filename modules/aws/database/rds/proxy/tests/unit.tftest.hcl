# Unit tests with a mock provider only: no AWS calls, no credentials. Account 111122223333.
# Late checks (data source pre- and postconditions, proxy and endpoint preconditions) are driven
# by override_data with fixed values per run.

mock_provider "aws" {
  mock_resource "aws_db_proxy" {
    defaults = {
      id       = "orders-dev-core"
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "orders-dev-core.proxy-c0abcdefghij.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = {
      name = "default"
    }
  }

  mock_resource "aws_db_proxy_endpoint" {
    defaults = {
      endpoint = "orders-dev-core-reader.endpoint.proxy-c0abcdefghij.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-core-proxy"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-core-alarm"
    }
  }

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

  mock_data "aws_subnet" {
    defaults = {
      vpc_id               = "vpc-0a1b2c3d4e5f60001"
      availability_zone_id = "use1-az1"
    }
  }

  mock_data "aws_vpc" {
    defaults = {
      id               = "vpc-0a1b2c3d4e5f60001"
      instance_tenancy = "default"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      vpc_id = "vpc-0a1b2c3d4e5f60001"
      name   = "orders-dev-proxy"
    }
  }

  mock_data "aws_secretsmanager_secret" {
    defaults = {
      kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

  mock_data "aws_db_instance" {
    defaults = {
      engine                = "postgres"
      replicate_source_db   = ""
      db_cluster_identifier = ""
      db_subnet_group       = "orders-dev-db"
    }
  }

  mock_data "aws_rds_cluster" {
    defaults = {
      engine               = "aurora-postgresql"
      engine_mode          = "provisioned"
      db_subnet_group_name = "orders-dev-db"
    }
  }

  mock_data "aws_db_subnet_group" {
    defaults = {
      name   = "orders-dev-db"
      vpc_id = "vpc-0a1b2c3d4e5f60001"
    }
  }
}

# The second subnet sits in another AZ; runs that test V19 and V20 override it.
override_data {
  target = data.aws_subnet.this["az2"]
  values = {
    vpc_id               = "vpc-0a1b2c3d4e5f60001"
    availability_zone_id = "use1-az2"
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "core"

  network = {
    subnets = {
      az1 = "subnet-0a1b2c3d4e5f60001"
      az2 = "subnet-0a1b2c3d4e5f60002"
    }
    security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  }

  secret_arns = {
    app = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf"
  }

  target = {
    type = "instance"
    arn  = "arn:aws:rds:us-east-1:111122223333:db:orders-db"
  }
}

# ---------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_db_proxy.this.engine_family == "POSTGRESQL" && aws_db_proxy.this.require_tls == true && aws_db_proxy.this.default_auth_scheme == "NONE"
    error_message = "The proxy is POSTGRESQL, requires TLS and uses Secrets Manager authentication (default_auth_scheme NONE)."
  }

  assert {
    condition     = aws_db_proxy.this.idle_client_timeout == 1800 && aws_db_proxy.this.debug_logging == null
    error_message = "idle_client_timeout defaults to 1800 and debug_logging is not set."
  }

  assert {
    condition = [for a in aws_db_proxy.this.auth : {
      auth_scheme               = a.auth_scheme
      secret_arn                = a.secret_arn
      iam_auth                  = a.iam_auth
      client_password_auth_type = a.client_password_auth_type
      description               = a.description
      }] == [{
      auth_scheme               = "SECRETS"
      secret_arn                = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf"
      iam_auth                  = "REQUIRED"
      client_password_auth_type = "POSTGRES_SCRAM_SHA_256"
      description               = "app"
    }]
    error_message = "One auth block per secret: SECRETS, iam_auth REQUIRED, POSTGRES_SCRAM_SHA_256, labelled by the secret_arns key."
  }

  assert {
    condition     = aws_db_proxy.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-core", ManagedBy = "Terraform" })
    error_message = "The proxy carries exactly the four governance tags."
  }

  assert {
    condition     = aws_db_proxy.this.name == "orders-dev-core" && output.name == "orders-dev-core"
    error_message = "The proxy name is <application>-<environment>-<name>."
  }

  assert {
    condition     = output.id == "prx-0123456789abcdef0"
    error_message = "id is the prx- resource ID from the proxy ARN."
  }

  assert {
    condition     = output.arn == "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0" && output.endpoint == "orders-dev-core.proxy-c0abcdefghij.us-east-1.rds.amazonaws.com"
    error_message = "arn and endpoint come from the proxy."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/orders-dev-core-proxy" && aws_db_proxy.this.role_arn == output.role_arn
    error_message = "The proxy uses the role created through security/iam/role."
  }

  assert {
    condition     = output.alarm_arns == {} && output.endpoints == {}
    error_message = "No alarms and no additional endpoints by default."
  }

  assert {
    condition     = toset(aws_db_proxy.this.vpc_subnet_ids) == toset(["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]) && toset(aws_db_proxy.this.vpc_security_group_ids) == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The proxy uses the caller's subnets and security groups."
  }
}

# OQ19: Terraform 1.16.0 cannot reference child-module resources from a root test, so the policy
# is asserted on local.role_policy_json, the value iam.tf passes as the role's only inline policy
# (secrets). The trust policy (rds.amazonaws.com, no conditions) is rendered by security/iam/role
# from trusted_services and is covered by that module's tests and the sandbox run.
run "role_policy_least_privilege" {
  command = apply

  variables {
    secret_arns = {
      app      = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf"
      readonly = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-readonly-GhIjKl"
      admin    = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-admin-MnOpQr"
    }
  }

  override_data {
    target = data.aws_kms_key.secret["admin"]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition = jsondecode(local.role_policy_json).Statement == [
      {
        Sid    = "ReadProxySecrets"
        Effect = "Allow"
        Action = "secretsmanager:GetSecretValue"
        Resource = [
          "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-admin-MnOpQr",
          "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf",
          "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-readonly-GhIjKl",
        ]
      },
      {
        Sid    = "DecryptProxySecrets"
        Effect = "Allow"
        Action = "kms:Decrypt"
        Resource = [
          "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e",
          "arn:aws:kms:us-east-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f",
        ]
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.us-east-1.amazonaws.com"
          }
        }
      },
    ]
    error_message = "The policy allows GetSecretValue on exactly the secret ARNs and kms:Decrypt on exactly the distinct secret keys through Secrets Manager in us-east-1."
  }

  assert {
    condition     = !strcontains(local.role_policy_json, "*") && !strcontains(local.role_policy_json, "DescribeSecret")
    error_message = "The policy has no * and no DescribeSecret."
  }

  assert {
    condition     = module.role.name == "orders-dev-core-proxy"
    error_message = "The role is <rendered>-proxy."
  }
}

run "tags_governance" {
  command = apply

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    tags = {
      Name        = "caller-name"
      Application = "caller-app"
      Environment = "caller-env"
      ManagedBy   = "caller"
      CostCentre  = "cc-42"
    }
    endpoints = {
      reader = {}
    }
  }

  assert {
    condition     = aws_db_proxy.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-core", ManagedBy = "Terraform", CostCentre = "cc-42" })
    error_message = "Governance tags win over caller tags; extra caller tags are kept."
  }

  assert {
    condition     = aws_db_proxy_endpoint.this["reader"].tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-core-reader", ManagedBy = "Terraform", CostCentre = "cc-42" })
    error_message = "An endpoint overrides only Name, with <rendered>-<key>."
  }
}

run "tags_46_pass" {
  command = plan

  variables {
    tags = { for index in range(46) : "key${index}" => "value" }
  }

  assert {
    condition     = length(aws_db_proxy.this.tags) == 50
    error_message = "46 caller tags plus the 4 governance tags are accepted."
  }
}

run "target_instance" {
  command = plan

  assert {
    condition     = aws_db_proxy_target.this.db_instance_identifier == "orders-db" && aws_db_proxy_target.this.db_cluster_identifier == null
    error_message = "A db: ARN registers the instance identifier and no cluster identifier."
  }

  assert {
    condition     = length(data.aws_db_instance.target) == 1 && length(data.aws_rds_cluster.target) == 0
    error_message = "An instance target reads the instance, not a cluster."
  }
}

run "target_cluster" {
  command = plan

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
  }

  assert {
    condition     = aws_db_proxy_target.this.db_cluster_identifier == "orders-aurora" && aws_db_proxy_target.this.db_instance_identifier == null
    error_message = "A cluster: ARN registers the cluster identifier and no instance identifier."
  }

  assert {
    condition     = length(data.aws_rds_cluster.target) == 1 && length(data.aws_db_instance.target) == 0
    error_message = "A cluster target reads the cluster, not an instance."
  }
}

run "secrets" {
  command = plan

  variables {
    secret_arns = {
      app      = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf"
      readonly = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-readonly-GhIjKl"
      admin    = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-admin-MnOpQr"
    }
  }

  override_data {
    target = data.aws_kms_key.secret["admin"]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = length(aws_db_proxy.this.auth) == 3 && toset([for a in aws_db_proxy.this.auth : a.description]) == toset(["app", "readonly", "admin"])
    error_message = "One auth block per secret."
  }

  assert {
    condition     = local.secret_key_arns == tolist(["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", "arn:aws:kms:us-east-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"])
    error_message = "Two secrets share one key: the policy lists each key once."
  }
}

run "connection_pool_defaults" {
  command = plan

  assert {
    condition = (
      aws_db_proxy_default_target_group.this.connection_pool_config[0].max_connections_percent == 100 &&
      aws_db_proxy_default_target_group.this.connection_pool_config[0].max_idle_connections_percent == 50 &&
      aws_db_proxy_default_target_group.this.connection_pool_config[0].connection_borrow_timeout == 120 &&
      aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == null
    )
    error_message = "Defaults send max 100, idle 50, borrow 120 and no init query."
  }

  assert {
    condition     = length(coalesce(aws_db_proxy_default_target_group.this.connection_pool_config[0].session_pinning_filters, [])) == 0
    error_message = "No session pinning filters (PostgreSQL does not support them)."
  }
}

run "connection_pool_half_of_max" {
  command = plan

  variables {
    connection = {
      idle_client_timeout     = 600
      max_connections_percent = 30
      init_query              = "SET statement_timeout = 30000"
    }
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].max_connections_percent == 30 && aws_db_proxy_default_target_group.this.connection_pool_config[0].max_idle_connections_percent == 15
    error_message = "max_connections_percent 30 with idle null sends idle 15 (half, not the provider default 50)."
  }

  assert {
    condition     = aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query == "SET statement_timeout = 30000" && aws_db_proxy.this.idle_client_timeout == 600
    error_message = "init_query and idle_client_timeout reach the resources."
  }
}

run "endpoints" {
  command = apply

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    endpoints = {
      reader = {}
      writer = { target_role = "READ_WRITE" }
    }
  }

  assert {
    condition     = aws_db_proxy_endpoint.this["reader"].target_role == "READ_ONLY" && aws_db_proxy_endpoint.this["writer"].target_role == "READ_WRITE"
    error_message = "target_role defaults to READ_ONLY and READ_WRITE is passed through."
  }

  assert {
    condition     = aws_db_proxy_endpoint.this["reader"].db_proxy_endpoint_name == "orders-dev-core-reader" && aws_db_proxy_endpoint.this["writer"].db_proxy_endpoint_name == "orders-dev-core-writer"
    error_message = "Endpoints are named <rendered>-<key>."
  }

  assert {
    condition     = alltrue([for e in aws_db_proxy_endpoint.this : toset(e.vpc_security_group_ids) == toset(["sg-0a1b2c3d4e5f60001"]) && toset(e.vpc_subnet_ids) == toset(["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"])])
    error_message = "Endpoints use network.security_group_ids and the proxy subnets."
  }

  assert {
    condition     = keys(output.endpoints) == ["reader", "writer"] && output.endpoints["reader"] == "orders-dev-core-reader.endpoint.proxy-c0abcdefghij.us-east-1.rds.amazonaws.com"
    error_message = "The endpoints output is keyed by the endpoints key."
  }
}

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
      thresholds    = { availability = 95 }
      disabled      = ["client_connections_setup_failed_auth"]
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["availability", "connection_pool_saturation", "database_connections_setup_failed"]
    error_message = "disabled skips client_connections_setup_failed_auth; the other three alarms exist."
  }

  assert {
    condition     = local.alarms_enabled["availability"].threshold == 95 && local.alarms_enabled["database_connections_setup_failed"].threshold == 0 && local.alarms_enabled["connection_pool_saturation"].threshold == 90
    error_message = "A thresholds entry overrides one default; the others keep theirs."
  }

  assert {
    condition = (
      local.alarms_enabled["availability"].namespace == "AWS/RDS" &&
      local.alarms_enabled["availability"].metric_name == "AvailabilityPercentage" &&
      local.alarms_enabled["availability"].dimensions == { ProxyName = "orders-dev-core", TargetGroup = "default", TargetRole = "READ_WRITE" } &&
      local.alarms_enabled["availability"].treat_missing_data == "notBreaching"
    )
    error_message = "availability watches AWS/RDS AvailabilityPercentage for the default READ_WRITE target and treats missing data as not breaching."
  }

  assert {
    condition = (
      local.alarms_enabled["connection_pool_saturation"].metric_queries["connections"].metric_name == "DatabaseConnections" &&
      local.alarms_enabled["connection_pool_saturation"].metric_queries["allowed"].metric_name == "MaxDatabaseConnectionsAllowed" &&
      local.alarms_enabled["connection_pool_saturation"].metric_queries["saturation"].expression == "100 * connections / allowed" &&
      local.alarms_enabled["connection_pool_saturation"].treat_missing_data == "notBreaching"
    )
    error_message = "connection_pool_saturation is 100 * DatabaseConnections / MaxDatabaseConnectionsAllowed."
  }

  assert {
    condition     = module.alarms.alarm_names["availability"] == "orders-dev-core-availability"
    error_message = "Alarm names are <rendered>-<key>."
  }
}

run "alarms_all_keys" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
    }
  }

  assert {
    condition     = keys(local.alarms_enabled) == ["availability", "client_connections_setup_failed_auth", "connection_pool_saturation", "database_connections_setup_failed"]
    error_message = "alarms.create = true creates the four documented keys."
  }
}

run "alarms_off" {
  command = plan

  assert {
    condition     = length(module.alarms.alarm_names) == 0 && local.alarms_enabled == {}
    error_message = "alarms.create = false (default) creates no alarm."
  }
}

run "iam_auth_disabled" {
  command = plan

  variables {
    auth = {
      iam_auth                  = "DISABLED"
      client_password_auth_type = "POSTGRES_MD5"
    }
  }

  assert {
    condition     = alltrue([for a in aws_db_proxy.this.auth : a.iam_auth == "DISABLED" && a.client_password_auth_type == "POSTGRES_MD5"])
    error_message = "auth.iam_auth and auth.client_password_auth_type reach every auth block."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs: each expects exactly one failing object. Plan-time rules (V1 to V13) fail on the
# variable; late checks (V14 to V28) fail on the data source or resource that carries them.
# ---------------------------------------------------------------------------------------------

# V1
run "v1_environment_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

# V2
run "v2_application_uppercase" {
  command = plan

  variables {
    application = "Orders"
  }

  expect_failures = [var.application]
}

# V2
run "v2_application_leading_digit" {
  command = plan

  variables {
    application = "1orders"
  }

  expect_failures = [var.application]
}

# V2
run "v2_application_double_hyphen" {
  command = plan

  variables {
    application = "or--ders"
  }

  expect_failures = [var.application]
}

# V2
run "v2_application_trailing_hyphen" {
  command = plan

  variables {
    application = "orders-"
  }

  expect_failures = [var.application]
}

# V2
run "v2_name_underscore" {
  command = plan

  variables {
    name = "co_re"
  }

  expect_failures = [var.name]
}

# V3: orders-dev- plus 53 characters is 64
run "v3_rendered_name_64" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

# V4
run "v4_tags_47" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# V5
run "v5_one_subnet" {
  command = plan

  variables {
    network = {
      subnets            = { az1 = "subnet-0a1b2c3d4e5f60001" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }

  expect_failures = [var.network]
}

# V5
run "v5_bad_subnet_id" {
  command = plan

  variables {
    network = {
      subnets            = { az1 = "subnet-0a1b2c3d4e5f60001", az2 = "subnet-XYZ" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }

  expect_failures = [var.network]
}

# V5
run "v5_bad_subnet_label" {
  command = plan

  variables {
    network = {
      subnets            = { az1 = "subnet-0a1b2c3d4e5f60001", AZ2 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001"]
    }
  }

  expect_failures = [var.network]
}

# V6
run "v6_no_security_group" {
  command = plan

  variables {
    network = {
      subnets            = { az1 = "subnet-0a1b2c3d4e5f60001", az2 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = []
    }
  }

  expect_failures = [var.network]
}

# V6
run "v6_bad_security_group_id" {
  command = plan

  variables {
    network = {
      subnets            = { az1 = "subnet-0a1b2c3d4e5f60001", az2 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["sg-12"]
    }
  }

  expect_failures = [var.network]
}

# V6
run "v6_duplicate_security_group" {
  command = plan

  variables {
    network = {
      subnets            = { az1 = "subnet-0a1b2c3d4e5f60001", az2 = "subnet-0a1b2c3d4e5f60002" }
      security_group_ids = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60001"]
    }
  }

  expect_failures = [var.network]
}

# V7
run "v7_secrets_empty" {
  command = plan

  variables {
    secret_arns = {}
  }

  expect_failures = [var.secret_arns]
}

# V7
run "v7_secrets_201" {
  command = plan

  variables {
    secret_arns = { for index in range(201) : "s${index}" => "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-${index}-AbCdEf" }
  }

  expect_failures = [var.secret_arns]
}

# V7
run "v7_secret_sns_arn" {
  command = plan

  variables {
    secret_arns = { app = "arn:aws:sns:us-east-1:111122223333:orders-dev-app" }
  }

  expect_failures = [var.secret_arns]
}

# V7
run "v7_secret_role_arn" {
  command = plan

  variables {
    secret_arns = { app = "arn:aws:iam::111122223333:role/orders-dev-app" }
  }

  expect_failures = [var.secret_arns]
}

# V7
run "v7_secret_duplicate" {
  command = plan

  variables {
    secret_arns = { app = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf", other = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf" }
  }

  expect_failures = [var.secret_arns]
}

# V7
run "v7_secret_bad_label" {
  command = plan

  variables {
    secret_arns = { App = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf" }
  }

  expect_failures = [var.secret_arns]
}

# V8: a bare identifier, not an ARN
run "v8_target_alias" {
  command = plan

  variables {
    target = { type = "instance", arn = "orders-db" }
  }

  expect_failures = [var.target]
}

# V8
run "v8_target_proxy_arn" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0" }
  }

  expect_failures = [var.target]
}

# V8
run "v8_target_snapshot_arn" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws:rds:us-east-1:111122223333:snapshot:orders-db-snap" }
  }

  expect_failures = [var.target]
}

# V8
run "v8_target_uppercase" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws:rds:us-east-1:111122223333:db:Orders-DB" }
  }

  expect_failures = [var.target]
}

# V8
run "v8_target_sqs_arn" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws:sqs:us-east-1:111122223333:orders-db" }
  }

  expect_failures = [var.target]
}

# V8: target.type is instance or cluster
run "v8_target_type_invalid" {
  command = plan

  variables {
    target = { type = "db", arn = "arn:aws:rds:us-east-1:111122223333:db:orders-db" }
  }

  expect_failures = [var.target]
}

# V8: the ARN's resource type must match target.type (checked before the read)
run "v8_target_type_instance_with_cluster_arn" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
  }

  expect_failures = [data.aws_db_instance.target]
}

# V8: the ARN's resource type must match target.type (checked before the read)
run "v8_target_type_cluster_with_instance_arn" {
  command = plan

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:db:orders-db" }
  }

  expect_failures = [data.aws_rds_cluster.target]
}

# V9
run "v9_iam_auth_enabled" {
  command = plan

  variables {
    auth = { iam_auth = "ENABLED" }
  }

  expect_failures = [var.auth]
}

# V9
run "v9_mysql_password_auth" {
  command = plan

  variables {
    auth = { client_password_auth_type = "MYSQL_NATIVE_PASSWORD" }
  }

  expect_failures = [var.auth]
}

# V10
run "v10_idle_client_timeout_0" {
  command = plan

  variables {
    connection = { idle_client_timeout = 0 }
  }

  expect_failures = [var.connection]
}

# V10
run "v10_max_connections_0" {
  command = plan

  variables {
    connection = { max_connections_percent = 0 }
  }

  expect_failures = [var.connection]
}

# V10
run "v10_max_connections_101" {
  command = plan

  variables {
    connection = { max_connections_percent = 101 }
  }

  expect_failures = [var.connection]
}

# V10
run "v10_borrow_timeout_301" {
  command = plan

  variables {
    connection = { connection_borrow_timeout = 301 }
  }

  expect_failures = [var.connection]
}

# V10
run "v10_idle_above_max" {
  command = plan

  variables {
    connection = { max_idle_connections_percent = 101 }
  }

  expect_failures = [var.connection]
}

# V10: cross-field
run "v10_idle_above_lowered_max" {
  command = plan

  variables {
    connection = { max_connections_percent = 30, max_idle_connections_percent = 40 }
  }

  expect_failures = [var.connection]
}

# V10
run "v10_init_query_empty" {
  command = plan

  variables {
    connection = { init_query = "" }
  }

  expect_failures = [var.connection]
}

# V11
run "v11_endpoints_21" {
  command = plan

  variables {
    target    = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    endpoints = { for index in range(21) : "e${index}" => {} }
  }

  expect_failures = [var.endpoints]
}

# V11
run "v11_endpoint_bad_key" {
  command = plan

  variables {
    target    = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    endpoints = { Reader_1 = {} }
  }

  expect_failures = [var.endpoints]
}

# V11
run "v11_endpoint_bad_role" {
  command = plan

  variables {
    target    = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    endpoints = { reader = { target_role = "ANY" } }
  }

  expect_failures = [var.endpoints]
}

# V11: orders-dev-core- plus 48 characters is 64
run "v11_endpoint_name_too_long" {
  command = plan

  variables {
    target    = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    endpoints = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = {} }
  }

  expect_failures = [var.endpoints]
}

# V11: cross-variable
run "v11_endpoint_instance_target" {
  command = plan

  variables {
    endpoints = { reader = {} }
  }

  expect_failures = [var.endpoints]
}

# V12
run "v12_unknown_threshold_key" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 80 } }
  }

  expect_failures = [var.alarms]
}

# V12
run "v12_unknown_disabled_key" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

# V12
run "v12_availability_101" {
  command = plan

  variables {
    alarms = { thresholds = { availability = 101 } }
  }

  expect_failures = [var.alarms]
}

# V12
run "v12_bad_topic_arn" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:alerts" }
  }

  expect_failures = [var.alarms]
}

# V13
run "v13_bad_permissions_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# V14: the module message, before the read
run "v14_secret_other_account" {
  command = plan

  variables {
    secret_arns = { app = "arn:aws:secretsmanager:us-east-1:000000000000:secret:orders-dev-app-AbCdEf" }
  }

  expect_failures = [data.aws_secretsmanager_secret.this]
}

# V15
run "v15_secret_other_partition" {
  command = plan

  variables {
    secret_arns = { app = "arn:aws-us-gov:secretsmanager:us-east-1:111122223333:secret:orders-dev-app-AbCdEf" }
  }

  expect_failures = [data.aws_secretsmanager_secret.this]
}

# V16
run "v16_secret_other_region" {
  command = plan

  variables {
    secret_arns = { app = "arn:aws:secretsmanager:us-west-2:111122223333:secret:orders-dev-app-AbCdEf" }
  }

  expect_failures = [data.aws_secretsmanager_secret.this]
}

# V17: no kms_key_id means aws/secretsmanager
run "v17_secret_aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_secretsmanager_secret.this
    values = {
      kms_key_id = ""
    }
  }

  expect_failures = [data.aws_secretsmanager_secret.this]
}

# V18
run "v18_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.secret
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

  expect_failures = [data.aws_kms_key.secret]
}

# V18
run "v18_key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.secret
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

  expect_failures = [data.aws_kms_key.secret]
}

# V18
run "v18_key_rsa" {
  command = plan

  override_data {
    target = data.aws_kms_key.secret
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

  expect_failures = [data.aws_kms_key.secret]
}

# V18
run "v18_key_sign_verify" {
  command = plan

  override_data {
    target = data.aws_kms_key.secret
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.secret]
}

# V18
run "v18_key_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.secret
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }

  expect_failures = [data.aws_kms_key.secret]
}

# V19
run "v19_subnets_two_vpcs" {
  command = plan

  override_data {
    target = data.aws_subnet.this["az2"]
    values = {
      vpc_id               = "vpc-0f9e8d7c6b5a40001"
      availability_zone_id = "use1-az2"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V20
run "v20_subnets_one_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["az2"]
    values = {
      vpc_id               = "vpc-0a1b2c3d4e5f60001"
      availability_zone_id = "use1-az1"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V20
run "v20_subnet_unsupported_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["az2"]
    values = {
      vpc_id               = "vpc-0a1b2c3d4e5f60001"
      availability_zone_id = "use1-az3"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V21
run "v21_dedicated_tenancy" {
  command = plan

  override_data {
    target = data.aws_vpc.this
    values = {
      id               = "vpc-0a1b2c3d4e5f60001"
      instance_tenancy = "dedicated"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V22
run "v22_group_other_vpc" {
  command = plan

  override_data {
    target = data.aws_security_group.this
    values = {
      vpc_id = "vpc-0f9e8d7c6b5a40001"
      name   = "orders-dev-proxy"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V22
run "v22_group_default" {
  command = plan

  override_data {
    target = data.aws_security_group.this
    values = {
      vpc_id = "vpc-0a1b2c3d4e5f60001"
      name   = "default"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V23
run "v23_target_other_account" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws:rds:us-east-1:000000000000:db:orders-db" }
  }

  expect_failures = [data.aws_db_instance.target]
}

# V23
run "v23_target_other_region" {
  command = plan

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-west-2:111122223333:cluster:orders-aurora" }
  }

  expect_failures = [data.aws_rds_cluster.target]
}

# V23
run "v23_target_other_partition" {
  command = plan

  variables {
    target = { type = "instance", arn = "arn:aws-cn:rds:us-east-1:111122223333:db:orders-db" }
  }

  expect_failures = [data.aws_db_instance.target]
}

# V24: pass the cluster ARN
run "v24_instance_aurora_member" {
  command = plan

  override_data {
    target = data.aws_db_instance.target
    values = {
      engine                = "aurora-postgresql"
      replicate_source_db   = ""
      db_cluster_identifier = "orders-aurora"
      db_subnet_group       = "orders-dev-db"
    }
  }

  expect_failures = [data.aws_db_instance.target]
}

# V24
run "v24_instance_replica" {
  command = plan

  override_data {
    target = data.aws_db_instance.target
    values = {
      engine                = "postgres"
      replicate_source_db   = "orders-db-primary"
      db_cluster_identifier = ""
      db_subnet_group       = "orders-dev-db"
    }
  }

  expect_failures = [data.aws_db_instance.target]
}

# V24 (module addition): a postgres instance that belongs to a Multi-AZ DB cluster
run "v24_instance_multi_az_cluster_member" {
  command = plan

  override_data {
    target = data.aws_db_instance.target
    values = {
      engine                = "postgres"
      replicate_source_db   = ""
      db_cluster_identifier = "orders-maz"
      db_subnet_group       = "orders-dev-db"
    }
  }

  expect_failures = [data.aws_db_instance.target]
}

# V25
run "v25_cluster_aurora_mysql" {
  command = plan

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
  }

  override_data {
    target = data.aws_rds_cluster.target
    values = {
      engine               = "aurora-mysql"
      engine_mode          = "provisioned"
      db_subnet_group_name = "orders-dev-db"
    }
  }

  expect_failures = [data.aws_rds_cluster.target]
}

# V25
run "v25_cluster_serverless_v1" {
  command = plan

  variables {
    target = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
  }

  override_data {
    target = data.aws_rds_cluster.target
    values = {
      engine               = "aurora-postgresql"
      engine_mode          = "serverless"
      db_subnet_group_name = "orders-dev-db"
    }
  }

  expect_failures = [data.aws_rds_cluster.target]
}

# V26
run "v26_database_other_vpc" {
  command = plan

  override_data {
    target = data.aws_db_subnet_group.target
    values = {
      name   = "orders-dev-db"
      vpc_id = "vpc-0f9e8d7c6b5a40001"
    }
  }

  expect_failures = [aws_db_proxy.this]
}

# V27: a postgres (Multi-AZ DB) cluster takes no extra endpoints
run "v27_endpoints_multi_az_cluster" {
  command = plan

  variables {
    target    = { type = "cluster", arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders-aurora" }
    endpoints = { reader = {} }
  }

  override_data {
    target = data.aws_rds_cluster.target
    values = {
      engine               = "postgres"
      engine_mode          = "provisioned"
      db_subnet_group_name = "orders-dev-db"
    }
  }

  expect_failures = [aws_db_proxy_endpoint.this]
}

# V28: 120 secrets with long ARNs exceed 10,240 characters
run "v28_role_policy_too_large" {
  command = plan

  variables {
    secret_arns = { for index in range(120) : "s${index}" => "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-dev-application-database-user-number-${index}-with-a-long-name-AbCdEf" }
  }

  expect_failures = [aws_db_proxy.this]
}

# check: warning only
run "check_alarms_without_topic" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_topic]
}
