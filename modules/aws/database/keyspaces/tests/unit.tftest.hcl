# Plan and mock-apply runs only; no AWS calls. A missing or null kms_key_arn is a hard Terraform
# error (required, nullable = false) raised before any validation runs, so expect_failures cannot
# catch it and no run tests it.

mock_provider "aws" {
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

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_keyspaces_keyspace" {
    defaults = {
      id  = "core_prod_orders"
      arn = "arn:aws:cassandra:us-east-1:111122223333:/keyspace/core_prod_orders/"
    }
  }

  mock_resource "aws_keyspaces_table" {
    defaults = {
      arn = "arn:aws:cassandra:us-east-1:111122223333:/keyspace/core_prod_orders/table/mock"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:core-prod-orders-mock"
    }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application = "core"
  environment = "prod"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

# --- Positive runs -------------------------------------------------------------------------------

run "kms_key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "minimal" {
  command = apply

  assert {
    condition     = aws_keyspaces_keyspace.this.name == "core_prod_orders"
    error_message = "The keyspace name is <application>_<environment>_<name> with underscores."
  }

  assert {
    condition     = one(aws_keyspaces_keyspace.this.replication_specification).replication_strategy == "SINGLE_REGION"
    error_message = "The keyspace is single-Region."
  }

  assert {
    condition = aws_keyspaces_keyspace.this.tags == tomap({
      Application = "core"
      Environment = "prod"
      Name        = "core-prod-orders"
      ManagedBy   = "Terraform"
    })
    error_message = "The keyspace carries the four governance tags with a hyphenated Name."
  }

  assert {
    condition     = length(aws_keyspaces_table.this) == 0 && length(data.aws_iam_policy_document.reader) == 0 && length(data.aws_iam_policy_document.writer) == 0 && length(module.alarms) == 0
    error_message = "With no tables and alarms off the module creates only the keyspace."
  }

  assert {
    condition     = output.reader_policy_json == null && output.writer_policy_json == null
    error_message = "The policy outputs are null when tables = {}."
  }

  assert {
    condition     = output.table_arns == {} && output.alarm_arns == {}
    error_message = "table_arns and alarm_arns are empty maps."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn && output.name == "core_prod_orders" && output.id == "core_prod_orders"
    error_message = "kms_key_arn reads back the key; id and name are the keyspace name."
  }
}

run "multi_table" {
  command = apply

  variables {
    tags = { Team = "data" }
    tables = {
      events = {
        columns = {
          tenant_id  = "text"
          day        = "date"
          event_time = "timestamp"
          event_id   = "uuid"
          payload    = "text"
          labels     = "map<text, text>"
          tenant_cfg = "text"
        }
        partition_keys = ["tenant_id", "day"]
        clustering_keys = [
          { name = "event_time", order_by = "DESC" },
          { name = "event_id" },
        ]
        static_columns = ["tenant_cfg"]
        comment        = "Tenant events"
        ttl            = { custom_enabled = true, default_seconds = 2592000 }
      }
      users = {
        columns        = { user_id = "uuid", email = "text" }
        partition_keys = ["user_id"]
      }
    }
  }

  assert {
    condition     = toset(keys(aws_keyspaces_table.this)) == toset(["events", "users"]) && alltrue([for key, table in aws_keyspaces_table.this : table.table_name == key && table.keyspace_name == "core_prod_orders"])
    error_message = "One table per map key, named after the key, in the module's keyspace."
  }

  assert {
    condition = aws_keyspaces_table.this["events"].schema_definition[0].column == toset([
      { name = "tenant_id", type = "text" },
      { name = "day", type = "date" },
      { name = "event_time", type = "timestamp" },
      { name = "event_id", type = "uuid" },
      { name = "payload", type = "text" },
      { name = "labels", type = "map<text, text>" },
      { name = "tenant_cfg", type = "text" },
    ])
    error_message = "Every column is passed with its type."
  }

  assert {
    condition     = [for key in aws_keyspaces_table.this["events"].schema_definition[0].partition_key : key.name] == ["tenant_id", "day"]
    error_message = "Partition keys keep their order."
  }

  assert {
    condition = aws_keyspaces_table.this["events"].schema_definition[0].clustering_key == tolist([
      { name = "event_time", order_by = "DESC" },
      { name = "event_id", order_by = "ASC" },
    ])
    error_message = "Clustering keys keep their order; order_by defaults to ASC."
  }

  assert {
    condition     = aws_keyspaces_table.this["events"].schema_definition[0].static_column == toset([{ name = "tenant_cfg" }])
    error_message = "Static columns are passed."
  }

  assert {
    condition     = one(aws_keyspaces_table.this["events"].ttl).status == "ENABLED" && aws_keyspaces_table.this["events"].default_time_to_live == 2592000
    error_message = "Custom TTL is enabled and the default TTL is set on events."
  }

  assert {
    condition     = length(aws_keyspaces_table.this["users"].ttl) == 0 && aws_keyspaces_table.this["users"].default_time_to_live == null
    error_message = "users has no TTL settings."
  }

  assert {
    condition     = one(aws_keyspaces_table.this["events"].comment).message == "Tenant events" && length(aws_keyspaces_table.this["users"].comment) == 0
    error_message = "The comment is set only when given."
  }

  assert {
    condition     = length(aws_keyspaces_table.this["users"].schema_definition[0].clustering_key) == 0 && length(aws_keyspaces_table.this["users"].schema_definition[0].static_column) == 0
    error_message = "users has no clustering or static columns."
  }

  assert {
    condition = aws_keyspaces_table.this["events"].tags == tomap({
      Team        = "data"
      Application = "core"
      Environment = "prod"
      Name        = "core-prod-orders-events"
      ManagedBy   = "Terraform"
    })
    error_message = "Each table carries caller tags, governance tags and a table-specific Name."
  }

  assert {
    condition     = toset(keys(output.table_arns)) == toset(["events", "users"]) && output.reader_policy_json != null && output.writer_policy_json != null
    error_message = "table_arns has one entry per table and both policy outputs are set."
  }
}

run "fixed_values" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { user_id = "uuid" }
        partition_keys = ["user_id"]
      }
    }
  }

  assert {
    condition     = one(aws_keyspaces_table.this["users"].capacity_specification).throughput_mode == "PAY_PER_REQUEST"
    error_message = "Tables are on-demand."
  }

  assert {
    condition = (
      one(aws_keyspaces_table.this["users"].encryption_specification).type == "CUSTOMER_MANAGED_KMS_KEY" &&
      one(aws_keyspaces_table.this["users"].encryption_specification).kms_key_identifier == var.kms_key_arn
    )
    error_message = "Tables are encrypted with the caller's customer managed key."
  }

  assert {
    condition     = one(aws_keyspaces_table.this["users"].point_in_time_recovery).status == "ENABLED"
    error_message = "PITR is always on."
  }

  assert {
    condition     = length(aws_keyspaces_table.this["users"].client_side_timestamps) == 0
    error_message = "Client-side timestamps are not set."
  }
}

run "policies" {
  command = apply

  variables {
    tables = {
      users = {
        columns        = { user_id = "uuid" }
        partition_keys = ["user_id"]
      }
    }
  }

  assert {
    condition = (
      data.aws_iam_policy_document.reader["this"].statement[0].actions == toset(["cassandra:Select"]) &&
      data.aws_iam_policy_document.reader["this"].statement[0].resources == toset([
        "arn:aws:cassandra:us-east-1:111122223333:/keyspace/core_prod_orders/table/mock",
        "arn:aws:cassandra:us-east-1:111122223333:/keyspace/system*",
      ])
    )
    error_message = "Readers get cassandra:Select on the tables and the system keyspaces."
  }

  assert {
    condition = (
      data.aws_iam_policy_document.reader["this"].statement[1].actions == toset(["kms:Decrypt", "kms:DescribeKey"]) &&
      data.aws_iam_policy_document.reader["this"].statement[1].resources == toset([var.kms_key_arn]) &&
      one(data.aws_iam_policy_document.reader["this"].statement[1].condition).test == "StringLike" &&
      one(data.aws_iam_policy_document.reader["this"].statement[1].condition).variable == "kms:ViaService" &&
      one(data.aws_iam_policy_document.reader["this"].statement[1].condition).values == tolist(["cassandra.*.amazonaws.com"])
    )
    error_message = "Readers get kms:Decrypt and kms:DescribeKey through Keyspaces only."
  }

  assert {
    condition = (
      data.aws_iam_policy_document.writer["this"].statement[0].actions == toset(["cassandra:Select"]) &&
      data.aws_iam_policy_document.writer["this"].statement[1].actions == toset(["cassandra:Modify"]) &&
      data.aws_iam_policy_document.writer["this"].statement[1].resources == toset(["arn:aws:cassandra:us-east-1:111122223333:/keyspace/core_prod_orders/table/mock"])
    )
    error_message = "Writers get Select like readers plus cassandra:Modify on the tables only."
  }

  assert {
    condition = (
      data.aws_iam_policy_document.writer["this"].statement[2].actions == toset([
        "kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo",
      ]) &&
      data.aws_iam_policy_document.writer["this"].statement[2].resources == toset([var.kms_key_arn]) &&
      one(data.aws_iam_policy_document.writer["this"].statement[2].condition).values == tolist(["cassandra.*.amazonaws.com"])
    )
    error_message = "Writers get the explicit KMS key-user actions through Keyspaces only."
  }

  assert {
    condition     = alltrue([for doc in concat(values(data.aws_iam_policy_document.reader), values(data.aws_iam_policy_document.writer)) : alltrue([for s in doc.statement : !contains(s.actions, "*") && !contains(s.resources, "*")])])
    error_message = "No statement uses a bare * action or resource."
  }
}

run "alarms_on_one_disabled" {
  command = apply

  variables {
    tables = {
      events = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
      }
      users = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
      disabled      = ["storage_partition_throughput_exceeded"]
      thresholds    = { read_throttle_events = 25 }
    }
  }

  assert {
    condition = sort(keys(output.alarm_arns)) == tolist([
      "events/read_throttle_events", "events/system_errors", "events/write_throttle_events",
      "users/read_throttle_events", "users/system_errors", "users/write_throttle_events",
    ])
    error_message = "Alarm keys are <table_key>/<alarm_key>; the disabled key is skipped on every table."
  }

  assert {
    condition     = module.alarms["events"].alarm_names["system_errors"] == "core-prod-orders-events-system_errors"
    error_message = "Alarm names are <application>-<environment>-<name>-<table_key>-<alarm_key>."
  }

  assert {
    condition = (
      local.alarms["events"]["read_throttle_events"].threshold == 25 &&
      local.alarms["events"]["write_throttle_events"].threshold == 10 &&
      local.alarms["events"]["system_errors"].threshold == 1
    )
    error_message = "thresholds overrides one key; the others keep their defaults."
  }

  assert {
    condition = (
      local.alarms["users"]["system_errors"].metric_queries["e_total"].expression == "SUM([m_delete, m_insert, m_select, m_update])" &&
      local.alarms["users"]["system_errors"].metric_queries["m_select"].dimensions == { Keyspace = "core_prod_orders", TableName = "users", Operation = "SELECT" } &&
      local.alarms["users"]["system_errors"].metric_queries["m_select"].namespace == "AWS/Cassandra" &&
      local.alarms["users"]["system_errors"].metric_queries["m_select"].stat == "Sum" &&
      local.alarms["users"]["system_errors"].metric_queries["m_select"].period == 300 &&
      local.alarms["users"]["system_errors"].evaluation_periods == 1 &&
      local.alarms["users"]["system_errors"].treat_missing_data == "notBreaching"
    )
    error_message = "Each alarm sums the four operations in AWS/Cassandra, Sum over 300 seconds, one period, missing data not breaching."
  }
}

run "alarms_off_by_default" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
      }
    }
  }

  assert {
    condition     = length(module.alarms) == 0
    error_message = "Alarms are off by default."
  }
}

run "alarms_without_topic_warn" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
      }
    }
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

# --- Negative runs: inputs ------------------------------------------------------------------------

run "environment_invalid" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_hyphen" {
  command = plan

  variables {
    application = "core-api"
  }

  expect_failures = [var.application]
}

run "name_hyphen" {
  command = plan

  variables {
    name = "orders-v2"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long" {
  command = plan

  variables {
    application = "applicationname"
    name        = "a_rather_long_keyspace_name_xyz"
  }

  expect_failures = [var.name]
}

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_rejected" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "x" }
  }

  expect_failures = [var.tags]
}

# --- Negative runs: inline key check -------------------------------------------------------------

run "key_disabled" {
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

run "key_aws_managed" {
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

run "key_wrong_spec" {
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

run "key_wrong_usage" {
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

run "key_other_account" {
  command = plan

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

# --- Negative runs: tables -----------------------------------------------------------------------

run "table_key_invalid" {
  command = plan

  variables {
    tables = {
      Users = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "column_name_invalid" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid", "Email" = "text" }
        partition_keys = ["id"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_invalid" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid", email = "TEXT" }
        partition_keys = ["id"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "partition_keys_empty" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid" }
        partition_keys = []
      }
    }
  }

  expect_failures = [var.tables]
}

run "order_by_invalid" {
  command = plan

  variables {
    tables = {
      users = {
        columns         = { id = "uuid", created = "timestamp" }
        partition_keys  = ["id"]
        clustering_keys = [{ name = "created", order_by = "desc" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "key_column_missing" {
  command = plan

  variables {
    tables = {
      users = {
        columns         = { id = "uuid" }
        partition_keys  = ["id"]
        clustering_keys = [{ name = "created" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "static_column_is_key" {
  command = plan

  variables {
    tables = {
      users = {
        columns         = { id = "uuid", created = "timestamp" }
        partition_keys  = ["id"]
        clustering_keys = [{ name = "created" }]
        static_columns  = ["id"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "duplicate_key_columns" {
  command = plan

  variables {
    tables = {
      users = {
        columns         = { id = "uuid" }
        partition_keys  = ["id"]
        clustering_keys = [{ name = "id" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "static_without_clustering" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid", plan = "text" }
        partition_keys = ["id"]
        static_columns = ["plan"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "ttl_default_zero" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
        ttl            = { default_seconds = 0 }
      }
    }
  }

  expect_failures = [var.tables]
}

run "ttl_default_too_large" {
  command = plan

  variables {
    tables = {
      users = {
        columns        = { id = "uuid" }
        partition_keys = ["id"]
        ttl            = { default_seconds = 630720001 }
      }
    }
  }

  expect_failures = [var.tables]
}

# --- Negative runs: alarms -----------------------------------------------------------------------

run "alarm_unknown_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { latency = 5 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_unknown_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["system_error"] }
  }

  expect_failures = [var.alarms]
}

run "alarm_sns_topic_invalid" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops" }
  }

  expect_failures = [var.alarms]
}
