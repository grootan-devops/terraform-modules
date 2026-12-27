provider "aws" {
  region = "us-east-1"
}

variables {
  application = "ks-sbx"
  environment = "dev"
  name        = "main"
}

run "aws_key" {
  state_key = "aws-key"

  variables {
    name       = "plain"
    encryption = "aws_key"
    tables     = { items = { columns = { id = "uuid" }, partition_key = ["id"], point_in_time_recovery = false } }
  }

  assert {
    condition     = output.arn == "arn:aws:cassandra:us-east-1:${split(":", output.arn)[4]}:/keyspace/ks_sbx_dev_plain/" && endswith(output.table_arns["items"], ":/keyspace/ks_sbx_dev_plain/table/items")
    error_message = "AWS must create the keyspace and the table, with the ARNs that the policies use."
  }
}

run "aws_key_no_change" {
  command   = plan
  state_key = "aws-key"

  variables {
    name       = "plain"
    encryption = "aws_key"
    tables     = { items = { columns = { id = "uuid" }, partition_key = ["id"], point_in_time_recovery = false } }
  }

  assert {
    condition     = output.arn == run.aws_key.arn && aws_keyspaces_table.this["items"].arn == run.aws_key.table_arns["items"]
    error_message = "A second plan must keep the keyspace and the table."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    name        = "alerts"
    kms_key_arn = run.setup_kms.arn
  }
}

run "customer_key" {
  variables {
    kms_key_arn = run.setup_kms.arn

    tables = {
      events = {
        columns                = { tenant = "text", at = "timestamp", id = "timeuuid", owner = "text", labels = "map<text,int>", tags = "set<text>" }
        partition_key          = ["tenant"]
        clustering_key         = [{ name = "at", order = "DESC" }, { name = "id" }]
        static_columns         = ["owner"]
        ttl                    = { default_seconds = 3600 }
        client_side_timestamps = true
      }

      stock = {
        columns       = { id = "uuid", amount = "int" }
        partition_key = ["id"]

        capacity = {
          read  = { min = 1, max = 2, wait_after_adding_seconds = 0, wait_after_removing_seconds = 300 }
          write = { min = 1, max = 2, wait_after_adding_seconds = 60, schedules = { sale = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2, start = "2035-01-01T00:00:00Z", end = "2035-02-01T00:00:00Z" } } }
        }
      }
    }

    alarms = { create = true, sns_topic_arn = run.setup_topic.arn }
    alerts = { all = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = one(aws_keyspaces_table.this["events"].encryption_specification).kms_key_identifier == run.setup_kms.arn && one(aws_keyspaces_table.this["events"].point_in_time_recovery).status == "ENABLED"
    error_message = "AWS must return the key as it was given, and recovery must be on."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this) == 2 && startswith(aws_appautoscaling_policy.this["stock/read"].arn, "arn:")
    error_message = "AWS must scale the table."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["stock/read"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 300 && aws_appautoscaling_policy.this["stock/write"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 60 && aws_appautoscaling_scheduled_action.this["stock/write/sale"].start_time == "2035-01-01T00:00:00Z" && aws_appautoscaling_scheduled_action.this["stock/write/sale"].end_time == "2035-02-01T00:00:00Z"
    error_message = "AWS must keep the waiting times and the dates of the schedule."
  }

  assert {
    condition     = length(output.alarm_arns) == 14 && startswith(aws_cloudwatch_event_rule.alert["all"].arn, "arn:")
    error_message = "AWS must accept the queries of the alarms and the event pattern."
  }
}

run "types" {
  state_key = "types"

  variables {
    name       = "typed"
    encryption = "aws_key"

    types = {
      address = { street = "text", numbers = "set<int>" }
      contact = { name = "text", home = "frozen<address>", others = "list<frozen<address>>", labels = "frozen<map<text, frozen<list<text>>>>" }
    }

    tables = {
      people = {
        columns                = { id = "uuid", ship_to = "frozen<address>", bill_to = "address", contact = "contact" }
        partition_key          = ["id"]
        point_in_time_recovery = false
      }
    }
  }

  assert {
    condition     = { for column in aws_keyspaces_table.this["people"].schema_definition[0].column : column.name => column.type } == { id = "uuid", ship_to = "frozen<address>", bill_to = "address", contact = "contact" }
    error_message = "AWS must take the types, and return the columns as they were given."
  }
}

run "types_no_change" {
  command   = plan
  state_key = "types"

  variables {
    name       = "typed"
    encryption = "aws_key"

    types = {
      address = { street = "text", numbers = "set<int>" }
      contact = { name = "text", home = "frozen<address>", others = "list<frozen<address>>", labels = "frozen<map<text, frozen<list<text>>>>" }
    }

    tables = {
      people = {
        columns                = { id = "uuid", ship_to = "frozen<address>", bill_to = "address", contact = "contact" }
        partition_key          = ["id"]
        point_in_time_recovery = false
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["people"].arn == run.types.table_arns["people"]
    error_message = "A second plan must keep the types and the table."
  }
}

run "setup_role" {
  state_key = "role"

  module {
    source = "../../security/iam/role"
  }

  variables {
    trusted_services = ["lambda.amazonaws.com"]
    inline_policies  = { read = { json = run.customer_key.reader_policy_json }, write = { json = run.customer_key.writer_policy_json } }
  }

  assert {
    condition     = startswith(output.arn, "arn:")
    error_message = "AWS must accept both policies."
  }
}

run "changed_in_place" {
  variables {
    kms_key_arn = run.setup_kms.arn

    tables = {
      events = {
        columns                = { tenant = "text", at = "timestamp", id = "timeuuid", owner = "text", labels = "map<text,int>", tags = "set<text>" }
        partition_key          = ["tenant"]
        clustering_key         = [{ name = "at", order = "DESC" }, { name = "id" }]
        static_columns         = ["owner"]
        ttl                    = {}
        client_side_timestamps = true
      }

      stock = {
        columns       = { id = "uuid", amount = "int" }
        partition_key = ["id"]
        ttl           = { default_seconds = 3600 }

        capacity = {
          read  = { min = 2, max = 2, wait_after_adding_seconds = 0, wait_after_removing_seconds = 300 }
          write = { min = 1, max = 2, wait_after_adding_seconds = 60, wait_after_removing_seconds = 600, schedules = { sale = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2, start = "2035-01-02T00:00:00Z", end = "2035-02-01T00:00:00Z" } } }
        }
      }
    }
  }

  assert {
    condition     = output.table_arns == run.customer_key.table_arns && length(output.alarm_arns) == 0
    error_message = "A first ttl and another capacity must keep the tables."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["stock/write"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 600 && aws_appautoscaling_scheduled_action.this["stock/write/sale"].start_time == "2035-01-02T00:00:00Z" && aws_appautoscaling_scheduled_action.this["stock/write/sale"].end_time == "2035-02-01T00:00:00Z"
    error_message = "AWS must change a waiting time and one date of the schedule."
  }
}

run "changed_no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn

    tables = {
      events = {
        columns                = { tenant = "text", at = "timestamp", id = "timeuuid", owner = "text", labels = "map<text,int>", tags = "set<text>" }
        partition_key          = ["tenant"]
        clustering_key         = [{ name = "at", order = "DESC" }, { name = "id" }]
        static_columns         = ["owner"]
        ttl                    = {}
        client_side_timestamps = true
      }

      stock = {
        columns       = { id = "uuid", amount = "int" }
        partition_key = ["id"]
        ttl           = { default_seconds = 3600 }

        capacity = {
          read  = { min = 2, max = 2, wait_after_adding_seconds = 0, wait_after_removing_seconds = 300 }
          write = { min = 1, max = 2, wait_after_adding_seconds = 60, wait_after_removing_seconds = 600, schedules = { sale = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2, start = "2035-01-02T00:00:00Z", end = "2035-02-01T00:00:00Z" } } }
        }
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["events"].arn == run.customer_key.table_arns["events"] && aws_keyspaces_table.this["stock"].arn == run.customer_key.table_arns["stock"]
    error_message = "A second plan must not replace a table: AWS must return the column types as they were given."
  }
}

run "add_to_keyspace" {
  state_key = "added"

  variables {
    name            = "added"
    create_keyspace = false
    keyspace_name   = run.changed_in_place.id
    kms_key_arn     = run.setup_kms.arn
    tables          = { more = { columns = { id = "uuid" }, partition_key = ["id"], point_in_time_recovery = false } }
  }

  assert {
    condition     = output.arn == run.changed_in_place.arn && endswith(output.table_arns["more"], "/keyspace/${run.changed_in_place.id}/table/more")
    error_message = "The table must be in the keyspace of the other call."
  }
}

run "replicas" {
  state_key = "replicas"

  variables {
    name            = "copied"
    encryption      = "aws_key"
    replica_regions = ["us-west-2"]
    tables          = { items = { columns = { id = "uuid" }, partition_key = ["id"], ttl = { default_seconds = 3600 }, point_in_time_recovery = false } }
    alarms          = { create = true }
  }

  assert {
    condition     = one(aws_keyspaces_keyspace.this[0].replication_specification).replication_strategy == "MULTI_REGION" && startswith(output.replica_arns["us-west-2"], "arn:")
    error_message = "AWS must copy the keyspace to the other Region."
  }
}

run "replicas_no_change" {
  command   = plan
  state_key = "replicas"

  variables {
    name            = "copied"
    encryption      = "aws_key"
    replica_regions = ["us-west-2"]
    tables          = { items = { columns = { id = "uuid" }, partition_key = ["id"], ttl = { default_seconds = 3600 }, point_in_time_recovery = false } }
    alarms          = { create = true }
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].arn == run.replicas.arn && aws_keyspaces_table.this["items"].arn == run.replicas.table_arns["items"]
    error_message = "A second plan must keep the copied keyspace and its table."
  }
}
