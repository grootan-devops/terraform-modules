variables {
  application = "shop"
  environment = "dev"
  name        = "web-orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  tables = {
    orders = {
      columns       = { order_id = "uuid", status = "text" }
      partition_key = ["order_id"]
    }
  }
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
    }
  }

  mock_resource "aws_keyspaces_keyspace" {
    defaults = { arn = "arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/" }
  }

  mock_resource "aws_keyspaces_table" {
    defaults = {
      id  = "shop_dev_web_orders/orders"
      arn = "arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/table/orders"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_keyspaces_keyspace.this[0].name == "shop_dev_web_orders" && aws_keyspaces_keyspace.this[0].replication_specification[0].replication_strategy == "SINGLE_REGION" && try(length(aws_keyspaces_keyspace.this[0].replication_specification[0].region_list), 0) == 0
    error_message = "The keyspace must have the rendered name with _ and no copy in another Region."
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-web-orders", ManagedBy = "Terraform" }) && aws_keyspaces_table.this["orders"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-web-orders-orders", ManagedBy = "Terraform" })
    error_message = "Keyspace and table must have the governance tags."
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].keyspace_name == "shop_dev_web_orders" && aws_keyspaces_table.this["orders"].table_name == "orders" && { for column in aws_keyspaces_table.this["orders"].schema_definition[0].column : column.name => column.type } == { order_id = "uuid", status = "text" } && aws_keyspaces_table.this["orders"].schema_definition[0].partition_key[*].name == tolist(["order_id"]) && length(aws_keyspaces_table.this["orders"].schema_definition[0].clustering_key) == 0 && length(aws_keyspaces_table.this["orders"].schema_definition[0].static_column) == 0
    error_message = "The table must have the columns and the key."
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].encryption_specification[0].type == "CUSTOMER_MANAGED_KMS_KEY" && aws_keyspaces_table.this["orders"].encryption_specification[0].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && length(data.aws_kms_key.this) == 1
    error_message = "The table must use your key."
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].point_in_time_recovery[0].status == "ENABLED" && aws_keyspaces_table.this["orders"].capacity_specification[0].throughput_mode == "PAY_PER_REQUEST" && aws_keyspaces_table.this["orders"].capacity_specification[0].read_capacity_units == null && aws_keyspaces_table.this["orders"].capacity_specification[0].write_capacity_units == null
    error_message = "Recovery is on, and you pay for each request."
  }

  assert {
    condition     = length(aws_keyspaces_table.this["orders"].ttl) == 0 && aws_keyspaces_table.this["orders"].default_time_to_live == null && length(aws_keyspaces_table.this["orders"].client_side_timestamps) == 0 && length(aws_appautoscaling_target.this) == 0 && length(aws_appautoscaling_policy.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0
    error_message = "Nothing that cannot be undone, and no scaling, alert or alarm."
  }

  assert {
    condition     = output.id == "shop_dev_web_orders" && output.arn == "arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/" && output.table_arns == tomap({ orders = "arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/table/orders" }) && length(output.replica_arns) == 0 && length(output.replica_table_arns) == 0
    error_message = "The outputs must name the keyspace and the table."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "Tables", Effect = "Allow", Action = ["cassandra:Select"], Resource = ["arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/table/orders"] }, { Sid = "SystemTables", Effect = "Allow", Action = ["cassandra:Select"], Resource = ["arn:aws:cassandra:us-east-1:111122223333:/keyspace/system*"] }, { Sid = "KeyThroughKeyspaces", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringLike = { "kms:ViaService" = "cassandra.*.amazonaws.com" } } }] }
    error_message = "The reader reads the table and the system tables, and uses the key only through Keyspaces."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Statement[0] == { Sid = "Tables", Effect = "Allow", Action = ["cassandra:Select", "cassandra:Modify"], Resource = ["arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/table/orders"] } && slice(jsondecode(output.writer_policy_json).Statement, 1, 3) == slice(jsondecode(output.reader_policy_json).Statement, 1, 3)
    error_message = "The writer also changes rows, but no system table and no table settings."
  }

}

run "nulls" {
  command   = apply
  state_key = "nulls"

  variables {
    tags            = null
    keyspace_name   = null
    create_keyspace = null
    replica_regions = null
    encryption      = null
    alarms          = null
    alerts          = null

    tables = {
      orders = {
        columns                = { order_id = "uuid" }
        partition_key          = ["order_id"]
        clustering_key         = null
        static_columns         = null
        ttl                    = null
        client_side_timestamps = null
        point_in_time_recovery = null
        capacity               = null
      }
    }
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].name == "shop_dev_web_orders" && aws_keyspaces_table.this["orders"].point_in_time_recovery[0].status == "ENABLED" && length(aws_keyspaces_table.this["orders"].ttl) == 0 && length(aws_keyspaces_table.this["orders"].client_side_timestamps) == 0 && aws_keyspaces_table.this["orders"].capacity_specification[0].throughput_mode == "PAY_PER_REQUEST" && aws_keyspaces_table.this["orders"].encryption_specification[0].type == "CUSTOMER_MANAGED_KMS_KEY" && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "null must be the same as not set."
  }

}

run "no_tables" {
  command   = apply
  state_key = "no-tables"

  variables {
    tables = null
  }

  assert {
    condition     = length(aws_keyspaces_table.this) == 0 && length(output.table_arns) == 0 && [for statement in jsondecode(output.reader_policy_json).Statement : statement.Sid] == ["SystemTables", "KeyThroughKeyspaces"]
    error_message = "A keyspace without tables is allowed, and gives no right on a table."
  }

}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    keyspace_name = "k234567890123456789012345678901234567890123456_8"
    tags          = { Team = "data", Environment = "wrong" }

    tables = {
      orders = {
        columns                = { tenant = "text", day = "date", at = "timestamp", id = "timeuuid", note = "map<text,int>", pair = "map<text,  uuid>", labels = "set<text>", owner = "text" }
        partition_key          = ["tenant", "day"]
        clustering_key         = [{ name = "at", order = "DESC" }, { name = "id" }]
        static_columns         = ["owner"]
        ttl                    = { default_seconds = 630720000 }
        client_side_timestamps = true
        point_in_time_recovery = false
      }
    }
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].name == "k234567890123456789012345678901234567890123456_8" && output.id == "k234567890123456789012345678901234567890123456_8" && aws_keyspaces_table.this["orders"].keyspace_name == "k234567890123456789012345678901234567890123456_8"
    error_message = "A name with 48 characters must reach the keyspace and the table."
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].tags["Team"] == "data" && aws_keyspaces_table.this["orders"].tags["Team"] == "data" && aws_keyspaces_table.this["orders"].tags["Environment"] == "dev"
    error_message = "The governance tags must win."
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].schema_definition[0].partition_key[*].name == tolist(["tenant", "day"]) && [for column in aws_keyspaces_table.this["orders"].schema_definition[0].clustering_key : "${column.name} ${column.order_by}"] == ["at DESC", "id ASC"] && [for column in aws_keyspaces_table.this["orders"].schema_definition[0].static_column : column.name] == ["owner"]
    error_message = "Keys keep their order, and the static column is set."
  }

  assert {
    condition     = { for column in aws_keyspaces_table.this["orders"].schema_definition[0].column : column.name => column.type if contains(["note", "pair", "labels"], column.name) } == { note = "map<text, int>", pair = "map<text, uuid>", labels = "set<text>" }
    error_message = "Types with two parts must have one space, as AWS writes them."
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].ttl[0].status == "ENABLED" && aws_keyspaces_table.this["orders"].default_time_to_live == 630720000 && aws_keyspaces_table.this["orders"].client_side_timestamps[0].status == "ENABLED" && aws_keyspaces_table.this["orders"].point_in_time_recovery[0].status == "DISABLED"
    error_message = "Each setting must reach the table."
  }

}

run "ttl_without_default" {
  command   = apply
  state_key = "ttl-without-default"

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        ttl           = {}
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].ttl[0].status == "ENABLED" && aws_keyspaces_table.this["orders"].default_time_to_live == null
    error_message = "An empty ttl only allows a time for single rows."
  }

}

run "ttl_shortest" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        ttl           = { default_seconds = 1 }
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].default_time_to_live == 1
    error_message = "One second is the shortest time."
  }

}

run "aws_key" {
  command   = apply
  state_key = "key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].encryption_specification[0].type == "AWS_OWNED_KMS_KEY" && aws_keyspaces_table.this["orders"].encryption_specification[0].kms_key_identifier == null && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must be sent to AWS, without a key of yours."
  }

  assert {
    condition     = [for statement in jsondecode(output.writer_policy_json).Statement : statement.Sid] == ["Tables", "SystemTables"]
    error_message = "Without a key of yours there is no key statement."
  }

}

run "customer_key_again" {
  command   = apply
  state_key = "key"

  assert {
    condition     = aws_keyspaces_table.this["orders"].encryption_specification[0].type == "CUSTOMER_MANAGED_KMS_KEY" && aws_keyspaces_table.this["orders"].arn == run.aws_key.table_arns["orders"]
    error_message = "The key changes in place."
  }

}

run "capacity" {
  command   = apply
  state_key = "capacity"

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 5, max = 100 }, write = { min = 1, max = 1, target_percent = 90 } }
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].capacity_specification[0].throughput_mode == "PROVISIONED" && aws_keyspaces_table.this["orders"].capacity_specification[0].read_capacity_units == 5 && aws_keyspaces_table.this["orders"].capacity_specification[0].write_capacity_units == 1
    error_message = "The table starts with the smallest capacity."
  }

  assert {
    condition     = { for key, target in aws_appautoscaling_target.this : key => [target.service_namespace, target.resource_id, target.scalable_dimension, tostring(target.min_capacity), tostring(target.max_capacity)] } == { "orders/read" = ["cassandra", "keyspace/shop_dev_web_orders/table/orders", "cassandra:table:ReadCapacityUnits", "5", "100"], "orders/write" = ["cassandra", "keyspace/shop_dev_web_orders/table/orders", "cassandra:table:WriteCapacityUnits", "1", "1"] } && aws_appautoscaling_target.this["orders/read"].tags["Name"] == "shop-dev-web-orders-orders"
    error_message = "Read and write scale on their own."
  }

  assert {
    condition     = { for key, policy in aws_appautoscaling_policy.this : key => [policy.name, policy.policy_type, policy.service_namespace, policy.resource_id, policy.scalable_dimension, tostring(policy.target_tracking_scaling_policy_configuration[0].target_value), policy.target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type] } == { "orders/read" = ["shop-dev-web-orders-orders-read", "TargetTrackingScaling", "cassandra", "keyspace/shop_dev_web_orders/table/orders", "cassandra:table:ReadCapacityUnits", "70", "CassandraReadCapacityUtilization"], "orders/write" = ["shop-dev-web-orders-orders-write", "TargetTrackingScaling", "cassandra", "keyspace/shop_dev_web_orders/table/orders", "cassandra:table:WriteCapacityUnits", "90", "CassandraWriteCapacityUtilization"] }
    error_message = "Each policy keeps the use near target_percent."
  }

}

run "capacity_changed" {
  command   = apply
  state_key = "capacity"

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 50, max = 200 }, write = { min = 1, max = 1, target_percent = 90 } }
      }
    }
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].capacity_specification[0].read_capacity_units == 5 && aws_appautoscaling_target.this["orders/read"].min_capacity == 50 && aws_appautoscaling_target.this["orders/read"].max_capacity == 200
    error_message = "The scaling changes the units of a table that exists, not Terraform."
  }

}

run "capacity_with_schedules" {
  command   = apply
  state_key = "capacity"

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 50, max = 200, schedules = { morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 100, max = 400 }, night = { expression = "cron(0 20 * * ? *)", min = 1, max = 10, start = "2027-11-20T00:00:00Z", end = "2027-11-30T00:00:00Z" } } }, write = { min = 1, max = 1, target_percent = 90, wait_after_adding_seconds = 60, wait_after_removing_seconds = 300 } }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = { for key, action in aws_appautoscaling_scheduled_action.this : key => [action.name, action.schedule, action.timezone, tostring(action.scalable_target_action[0].min_capacity), tostring(action.scalable_target_action[0].max_capacity)] } == { "orders/read/morning" = ["${aws_appautoscaling_policy.this["orders/read"].name}-morning", "cron(0 7 ? * MON-FRI *)", "Europe/Berlin", "100", "400"], "orders/read/night" = ["${aws_appautoscaling_policy.this["orders/read"].name}-night", "cron(0 20 * * ? *)", "UTC", "1", "10"] }
    error_message = "The schedules must set their own limits."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["orders/read/night"].start_time == "2027-11-20T00:00:00Z" && aws_appautoscaling_scheduled_action.this["orders/read/night"].end_time == "2027-11-30T00:00:00Z" && aws_appautoscaling_scheduled_action.this["orders/read/morning"].start_time == null && aws_appautoscaling_scheduled_action.this["orders/read/morning"].end_time == null
    error_message = "Only the named schedule may have a first and a last day."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["orders/write"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 60 && aws_appautoscaling_policy.this["orders/write"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 300 && aws_appautoscaling_policy.this["orders/read"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == null
    error_message = "The waiting times must reach the policy, and AWS decides without them."
  }

  assert {
    condition     = aws_appautoscaling_target.this["orders/read"].max_capacity == 200 && strcontains(jsonencode(local.alarms), "360")
    error_message = "The normal limits must stay, and the alarm counts from the highest max."
  }
}

run "capacity_removed_later" {
  command   = plan
  state_key = "capacity"

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "on_demand" {
  command   = apply
  state_key = "on-demand"

  assert {
    condition     = aws_keyspaces_table.this["orders"].capacity_specification[0].throughput_mode == "PAY_PER_REQUEST"
    error_message = "The table starts without capacity."
  }

}

run "capacity_added_later" {
  command   = plan
  state_key = "on-demand"

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 5, max = 100 }, write = { min = 1, max = 1, target_percent = 90 } }
      }
    }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "replicas" {
  command   = apply
  state_key = "replicas"

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2"]
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].replication_specification[0].replication_strategy == "MULTI_REGION" && aws_keyspaces_keyspace.this[0].replication_specification[0].region_list == toset(["eu-west-1", "us-east-1", "us-west-2"])
    error_message = "The own Region must be in the list too."
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].client_side_timestamps[0].status == "ENABLED"
    error_message = "AWS turns the timestamps on. Without them here each plan would replace the table."
  }

  assert {
    condition     = output.replica_arns == tomap({ eu-west-1 = "arn:aws:cassandra:eu-west-1:111122223333:/keyspace/shop_dev_web_orders/", us-west-2 = "arn:aws:cassandra:us-west-2:111122223333:/keyspace/shop_dev_web_orders/" }) && output.replica_table_arns == tomap({ eu-west-1 = tomap({ orders = "arn:aws:cassandra:eu-west-1:111122223333:/keyspace/shop_dev_web_orders/table/orders" }), us-west-2 = tomap({ orders = "arn:aws:cassandra:us-west-2:111122223333:/keyspace/shop_dev_web_orders/table/orders" }) })
    error_message = "Each Region has its own ARNs."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "Tables", Effect = "Allow", Action = ["cassandra:Select", "cassandra:Modify", "cassandra:SelectMultiRegionResource", "cassandra:ModifyMultiRegionResource"], Resource = ["arn:aws:cassandra:us-east-1:111122223333:/keyspace/shop_dev_web_orders/table/orders", "arn:aws:cassandra:eu-west-1:111122223333:/keyspace/shop_dev_web_orders/table/orders", "arn:aws:cassandra:us-west-2:111122223333:/keyspace/shop_dev_web_orders/table/orders"] }, { Sid = "SystemTables", Effect = "Allow", Action = ["cassandra:Select", "cassandra:SelectMultiRegionResource"], Resource = ["arn:aws:cassandra:eu-west-1:111122223333:/keyspace/system*", "arn:aws:cassandra:us-east-1:111122223333:/keyspace/system*", "arn:aws:cassandra:us-west-2:111122223333:/keyspace/system*"] }] }
    error_message = "The writer may use the table in every Region."
  }

}

run "replicas_plan_again" {
  command   = plan
  state_key = "replicas"

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2"]
  }

  assert {
    condition     = aws_keyspaces_keyspace.this[0].arn == run.replicas.arn
    error_message = "The same Regions change nothing."
  }

}

run "replicas_removed_later" {
  command   = plan
  state_key = "replicas"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [aws_keyspaces_keyspace.this]
}

run "replica_added_later" {
  command   = plan
  state_key = "replicas"

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2", "ap-south-1"]
  }

  expect_failures = [aws_keyspaces_keyspace.this]
}

run "add_to_keyspace" {
  command   = apply
  state_key = "add-to-keyspace"

  variables {
    create_keyspace = false
    keyspace_name   = "shared"
  }

  assert {
    condition     = length(aws_keyspaces_keyspace.this) == 0 && aws_keyspaces_table.this["orders"].keyspace_name == "shared" && output.id == "shared" && output.arn == "arn:aws:cassandra:us-east-1:111122223333:/keyspace/shared/"
    error_message = "The tables go into the keyspace that exists already."
  }

}

run "add_to_keyspace_with_replicas" {
  command   = apply
  state_key = "add-to-keyspace-with-replicas"

  variables {
    create_keyspace = false
    keyspace_name   = "shared"
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2"]
  }

  assert {
    condition     = aws_keyspaces_table.this["orders"].client_side_timestamps[0].status == "ENABLED" && output.replica_arns["eu-west-1"] == "arn:aws:cassandra:eu-west-1:111122223333:/keyspace/shared/"
    error_message = "Tables in a copied keyspace need the timestamps too."
  }

}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["orders_connection_limit", "orders_hot_partitions", "orders_read_throttles", "orders_system_errors", "orders_user_errors", "orders_write_throttles"])
    error_message = "Without capacity there is no alarm for the units."
  }

  assert {
    condition     = local.alarms["orders_read_throttles"].metric_queries["used"].expression == "SELECT SUM(ReadThrottleEvents) FROM \"AWS/Cassandra\" WHERE Keyspace = 'shop_dev_web_orders' AND TableName = 'orders'" && local.alarms["orders_read_throttles"].threshold == 10 && local.alarms["orders_read_throttles"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["orders_read_throttles"].treat_missing_data == "notBreaching" && local.alarms["orders_read_throttles"].evaluation_periods == 1 && local.alarms["orders_read_throttles"].metric_queries["used"].period == 300 && endswith(local.alarms["orders_read_throttles"].description, "Table shop_dev_web_orders.orders.")
    error_message = "The query sums all operations of the table."
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => "${split(")", split("(", alarm.metric_queries["used"].expression)[1])[0]} ${alarm.threshold}" } == { orders_connection_limit = "PerConnectionRequestRateExceeded 10", orders_hot_partitions = "StoragePartitionThroughputCapacityExceeded 10", orders_read_throttles = "ReadThrottleEvents 10", orders_system_errors = "SystemErrors 5", orders_user_errors = "UserErrors 10", orders_write_throttles = "WriteThrottleEvents 10" }
    error_message = "Each alarm has its metric and threshold."
  }

}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && length(aws_keyspaces_table.this) == 1
    error_message = "The alarms go, and the table stays."
  }

}

run "alarms_changed" {
  command   = apply
  state_key = "alarms-changed"

  variables {
    alarms = {
      create     = true
      disabled   = ["user_errors", "carts_system_errors", "carts_read_units"]
      thresholds = { read_units = 500, orders_read_units = 900, carts_read_units = 1, system_errors = 7, orders_write_units = 20 }
    }

    tables = {
      orders = { columns = { id = "uuid" }, partition_key = ["id"] }
      carts = {
        columns       = { id = "uuid" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 100 }, write = { min = 1, max = 50 } }
      }
      events = { columns = { id = "uuid" }, partition_key = ["id"] }
    }
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => alarm.threshold if strcontains(key, "_units") || endswith(key, "system_errors") } == { carts_write_units = 45, events_read_units = 500, events_system_errors = 7, orders_read_units = 900, orders_system_errors = 7, orders_write_units = 20 }
    error_message = "One table wins over all tables, disabled wins over both, and 90 percent of max is the default."
  }

  assert {
    condition     = !contains(keys(local.alarms), "orders_user_errors") && !contains(keys(local.alarms), "carts_user_errors") && contains(keys(output.alarm_arns), "carts_write_units")
    error_message = "A key without a table is off for all tables."
  }

  assert {
    condition     = local.alarms["carts_write_units"].metric_queries["used"].metric_name == "ConsumedWriteCapacityUnits" && local.alarms["carts_write_units"].metric_queries["used"].dimensions == tomap({ Keyspace = "shop_dev_web_orders", TableName = "carts" }) && local.alarms["carts_write_units"].metric_queries["used"].stat == "Sum" && !local.alarms["carts_write_units"].metric_queries["used"].return_data && local.alarms["carts_write_units"].metric_queries["per_second"].expression == "used / 300" && local.alarms["carts_write_units"].metric_queries["per_second"].return_data && local.alarms["events_read_units"].metric_queries["used"].metric_name == "ConsumedReadCapacityUnits"
    error_message = "The alarm compares units a second."
  }

}

run "alarms_replicas" {
  command   = apply
  state_key = "alarms-replicas"

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2"]
    alarms          = { create = true }
  }

  assert {
    condition     = local.alarms["orders_replication_latency"].threshold == 60000 && local.alarms["orders_replication_latency"].metric_queries["used"].expression == "SELECT MAX(ReplicationLatency) FROM \"AWS/Cassandra\" WHERE TableName = 'orders'"
    error_message = "With copies there is an alarm for late writes. AWS has no Keyspace in this metric."
  }

}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    alerts = {
      all     = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      deletes = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["table_deleted"], enabled = false }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern) == { "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventSource = ["cassandra.amazonaws.com"], "$or" = [{ eventName = ["AlterKeyspace"], requestParameters = { keyspaceName = ["shop_dev_web_orders"] } }, { eventName = ["DropKeyspace"], requestParameters = { keyspaceName = ["shop_dev_web_orders"] } }, { eventName = ["AlterTable"], requestParameters = { keyspaceName = ["shop_dev_web_orders"], tableName = ["orders"] }, userIdentity = { invokedBy = [{ exists = false }, { "anything-but" = "application-autoscaling.amazonaws.com" }] } }, { eventName = ["DropTable"], requestParameters = { keyspaceName = ["shop_dev_web_orders"], tableName = ["orders"] } }] } }
    error_message = "The rule must see only this keyspace and its tables, and not the auto scaling."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["deletes"].event_pattern) == { "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventSource = ["cassandra.amazonaws.com"], eventName = ["DropTable"], requestParameters = { keyspaceName = ["shop_dev_web_orders"], tableName = ["orders"] } } }
    error_message = "Only the chosen events."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].name == "shop-dev-web-orders-keyspaces-all" && aws_cloudwatch_event_rule.alert["all"].tags["Name"] == "shop-dev-web-orders-keyspaces-all" && aws_cloudwatch_event_rule.alert["all"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["all"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["deletes"].state == "DISABLED"
    error_message = "Rules are on the default bus, and enabled = false pauses one."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["all"].rule == "shop-dev-web-orders-keyspaces-all" && aws_cloudwatch_event_target.alert["all"].event_bus_name == "default" && aws_cloudwatch_event_target.alert["all"].target_id == "sns"
    error_message = "The messages go to the topic."
  }

}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0 && length(aws_keyspaces_table.this) == 1
    error_message = "The rules go, and the table stays."
  }

}

run "alerts_without_tables" {
  command   = apply
  state_key = "alerts-without-tables"

  variables {
    tables = {}
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern) == { "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventSource = ["cassandra.amazonaws.com"], "$or" = [{ eventName = ["AlterKeyspace"], requestParameters = { keyspaceName = ["shop_dev_web_orders"] } }, { eventName = ["DropKeyspace"], requestParameters = { keyspaceName = ["shop_dev_web_orders"] } }] } }
    error_message = "Without tables there is no empty list of tables, which EventBridge refuses."
  }

}

run "china" {
  command   = apply
  state_key = "china"

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[1].Resource == ["arn:aws-cn:cassandra:cn-north-1:111122223333:/keyspace/system*"] && jsondecode(output.reader_policy_json).Statement[2].Condition.StringLike["kms:ViaService"] == "cassandra.*.amazonaws.com.cn"
    error_message = "ARNs and service names must follow the partition."
  }

}

run "bad_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "application_starts_with_digit" {
  command = plan

  variables {
    application = "1shop"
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

run "name_too_long" {
  command = plan

  variables {
    keyspace_name = "orders"
    name          = "a234567890a234567890a234567890a234567890a234567890a234567890a234567890a234567890a2"
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "tag${index}" => "x" }
  }

  expect_failures = [var.tags]
}

run "empty_tag" {
  command = plan

  variables {
    tags = { Team = "" }
  }

  expect_failures = [var.tags]
}

run "bad_tag_key" {
  command = plan

  variables {
    tags = { "Team@home" = "x" }
  }

  expect_failures = [var.tags]
}

run "reserved_tag" {
  command = plan

  variables {
    tags = { "AWS:team" = "x" }
  }

  expect_failures = [var.tags]
}

run "keyspace_name_with_hyphen" {
  command = plan

  variables {
    keyspace_name = "shop-orders"
  }

  expect_failures = [var.keyspace_name]
}

run "keyspace_name_49" {
  command = plan

  variables {
    keyspace_name = "k2345678901234567890123456789012345678901234567_9"
  }

  expect_failures = [var.keyspace_name]
}

run "rendered_keyspace_name_49" {
  command = plan

  variables {
    name = "a234567890123456789012345678901234567890"
  }

  expect_failures = [var.keyspace_name]
}

run "keyspace_name_system" {
  command = plan

  variables {
    keyspace_name = "system_shop"
  }

  expect_failures = [var.keyspace_name]
}

run "rendered_keyspace_name_system" {
  command = plan

  variables {
    application = "systems"
  }

  expect_failures = [var.keyspace_name]
}

run "existing_keyspace_without_name" {
  command = plan

  variables {
    create_keyspace = false
  }

  expect_failures = [var.create_keyspace]
}

run "bad_replica_region" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "virginia"]
  }

  expect_failures = [var.replica_regions]
}

run "too_many_replicas" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2", "eu-west-2", "eu-west-3", "ap-south-1", "sa-east-1"]
  }

  expect_failures = [var.replica_regions]
}

run "replicas_with_customer_key" {
  command = plan

  variables {
    replica_regions = ["eu-west-1"]
  }

  expect_failures = [var.replica_regions]
}

run "replicas_with_capacity" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2"]

    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 5, max = 100 }, write = { min = 1, max = 1, target_percent = 90 } }
      }
    }
  }

  expect_failures = [var.replica_regions]
}

run "replica_in_own_region" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-east-1"]
  }

  expect_failures = [data.aws_region.current]
}

run "replicas_in_govcloud" {
  command = plan

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    replica_regions = ["eu-west-1", "us-west-2"]
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-us-gov", dns_suffix = "amazonaws.com" }
  }

  expect_failures = [aws_keyspaces_keyspace.this]
}

run "bad_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "key_id" {
  command = plan

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "customer_key_without_key" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "aws_key_with_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_pending" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "PendingDeletion", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_wrong_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "table_null" {
  command = plan

  variables {
    tables = { orders = null }
  }

  expect_failures = [var.tables]
}

run "table_name_upper" {
  command = plan

  variables {
    tables = { Orders = { columns = { id = "uuid" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "table_name_49" {
  command = plan

  variables {
    tables = { a234567890123456789012345678901234567890123456789 = { columns = { id = "uuid" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "column_name_upper" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", Note = "text" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_unknown" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", note = "string" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_varchar" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", note = "varchar" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_nested" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", note = "frozen<list<text>>" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_counter_in_list" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", note = "list<counter>" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_map_one_part" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", note = "map<text>" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "column_type_own" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", note = "address" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "partition_key_empty" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = []

      }
    }
  }

  expect_failures = [var.tables]
}

run "partition_key_unknown" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["other"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "key_column_twice" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "timestamp", note = "text" }
        partition_key  = ["id"]
        clustering_key = [{ name = "id" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "clustering_key_unknown" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "timestamp", note = "text" }
        partition_key  = ["id"]
        clustering_key = [{ name = "other" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "clustering_order" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "timestamp", note = "text" }
        partition_key  = ["id"]
        clustering_key = [{ name = "at", order = "asc" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "key_type_counter" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "counter" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "key_type_list" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "list<text>" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "key_type_set" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "set<text>" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "key_type_map" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "map<text, text>" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "clustering_key_type" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "set<text>" }
        partition_key  = ["id"]
        clustering_key = [{ name = "at" }]
      }
    }
  }

  expect_failures = [var.tables]
}

run "counter_with_other_column" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", hits = "counter", note = "text" }
        partition_key = ["id"]

      }
    }
  }

  expect_failures = [var.tables]
}

run "static_without_clustering_key" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "timestamp", note = "text" }
        partition_key  = ["id"]
        static_columns = ["note"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "static_unknown" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "timestamp", note = "text" }
        partition_key  = ["id"]
        clustering_key = [{ name = "at" }]
        static_columns = ["other"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "static_in_key" {
  command = plan

  variables {
    tables = {
      orders = {
        columns        = { id = "uuid", at = "timestamp", note = "text" }
        partition_key  = ["id"]
        clustering_key = [{ name = "at" }]
        static_columns = ["at"]
      }
    }
  }

  expect_failures = [var.tables]
}

run "ttl_zero" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        ttl           = { default_seconds = 0 }
      }
    }
  }

  expect_failures = [var.tables]
}

run "ttl_too_long" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        ttl           = { default_seconds = 630720001 }
      }
    }
  }

  expect_failures = [var.tables]
}

run "ttl_fraction" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        ttl           = { default_seconds = 1.5 }
      }
    }
  }

  expect_failures = [var.tables]
}

run "capacity_min_zero" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 0, max = 1 }, write = { min = 1, max = 1 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "capacity_max_below_min" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 5, max = 4 }, write = { min = 1, max = 1 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "capacity_min_fraction" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 1.5, max = 4 }, write = { min = 1, max = 1 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "capacity_max_fraction" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 4.5 }, write = { min = 1, max = 1 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "capacity_target_19" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 4, target_percent = 19 }, write = { min = 1, max = 1 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "capacity_target_91" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 4 }, write = { min = 1, max = 4, target_percent = 91 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "counters_and_types" {
  command = plan

  variables {
    tables = {
      hits  = { columns = { id = "uuid", at = "date", hits = "counter", clicks = "counter" }, partition_key = ["id"], clustering_key = [{ name = "at" }] }
      pairs = { columns = { id = "blob" }, partition_key = ["id"], capacity = { read = { min = 1, max = 1, target_percent = 20 }, write = { min = 1, max = 1 } } }
    }
  }

  assert {
    condition     = length(aws_keyspaces_table.this) == 2 && aws_appautoscaling_policy.this["pairs/read"].target_tracking_scaling_policy_configuration[0].target_value == 20
    error_message = "A table of counters and a key of the type blob are allowed."
  }

}

run "scaling_in_uae" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null

    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 5, max = 100 }, write = { min = 1, max = 1, target_percent = 90 } }
      }
    }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "me-central-1" }
  }

  expect_failures = [aws_appautoscaling_target.this]
}

run "alarm_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "alarm_unknown_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["errors"] }
  }

  expect_failures = [var.alarms]
}

run "alarm_unknown_table" {
  command = plan

  variables {
    alarms = { thresholds = { carts_read_units = 5 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_threshold_zero" {
  command = plan

  variables {
    alarms = { thresholds = { read_units = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alert_null" {
  command = plan

  variables {
    alerts = { all = null }
  }

  expect_failures = [var.alerts]
}

run "alert_label" {
  command = plan

  variables {
    alerts = { All = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_name_65" {
  command = plan

  variables {
    alerts = { a2345678901234567890123456789012345 = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_fifo_topic" {
  command = plan

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_unknown_event" {
  command = plan

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["deleted"] } }
  }

  expect_failures = [var.alerts]
}

run "alert_no_event" {
  command = plan

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "alert_table_events_without_tables" {
  command = plan

  variables {
    tables = {}
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["table_deleted"] } }
  }

  expect_failures = [var.alerts]
}

run "schema_first" {
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date", m = "map<text,int>" }, partition_key = ["id"] } }
  }
}

run "schema_column_new" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date", m = "map<text,int>", l = "list<text>" }, partition_key = ["id"] } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "schema_column_removed" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date" }, partition_key = ["id"] } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "schema_column_renamed" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date", labels = "map<text,int>" }, partition_key = ["id"] } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "schema_column_type" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "text", m = "map<text,int>" }, partition_key = ["id"] } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "schema_key" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date", m = "map<text,int>" }, partition_key = ["id", "at"] } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "schema_sort" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date", m = "map<text,int>" }, partition_key = ["id"], clustering_key = [{ name = "at" }] } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "schema_timestamps" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "schema"
    tables = { items = { columns = { id = "uuid", at = "date", m = "map<text,int>" }, partition_key = ["id"], client_side_timestamps = true } }
  }

  expect_failures = [aws_keyspaces_table.this]
}

run "keyspace_other_name_later" {
  command   = plan
  state_key = "schema-later"

  variables {
    name   = "other"
    tables = { items = { columns = { id = "uuid", at = "date", m = "map<text,int>" }, partition_key = ["id"] } }
  }

  expect_failures = [aws_keyspaces_keyspace.this]
}

run "refuse_tuple" {
  command = plan

  variables {
    tables = { items = { columns = { id = "uuid", pair = "tuple<text, int>" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "schedule_wrong_label" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 50, max = 200 }, write = { min = 1, max = 1, target_percent = 90, schedules = { "Day 1" = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5 } } } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "schedule_wrong_expression" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 50, max = 200 }, write = { min = 1, max = 1, target_percent = 90, schedules = { day = { expression = "0 7 * * *", min = 1, max = 5 } } } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "schedule_wrong_limits" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 50, max = 200 }, write = { min = 1, max = 1, target_percent = 90, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 5, max = 1 } } } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "schedule_wrong_low" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid", at = "timestamp", note = "text" }
        partition_key = ["id"]
        capacity      = { read = { min = 50, max = 200 }, write = { min = 1, max = 1, target_percent = 90, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 0, max = 5 } } } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "schedule_day_without_time" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 2, start = "2027-11-20" } } } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "schedule_end_before_start" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 1, max = 2, start = "2027-11-30T00:00:00Z", end = "2027-11-20T00:00:00Z" } } } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "wait_too_long" {
  command = plan

  variables {
    tables = {
      orders = {
        columns       = { id = "uuid" }
        partition_key = ["id"]
        capacity      = { read = { min = 1, max = 2 }, write = { min = 1, max = 2, wait_after_removing_seconds = 86401 } }
      }
    }
  }

  expect_failures = [var.tables]
}

run "types_on" {
  command   = apply
  state_key = "types"

  variables {
    types = {
      address    = { street = "text", numbers = "set<int>" }
      phone_book = { home = "frozen<address>", places = "map<text,frozen<address>>", labels = "frozen<map<text, frozen<list<text>>>>", old = "list<frozen<set<frozen<address>>>>" }
    }

    tables = {
      people = {
        columns       = { id = "uuid", ship_to = "frozen<address>", bill_to = "address" }
        partition_key = ["id"]
      }
    }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.type["address"].desired_state) == {
      KeyspaceName = "shop_dev_web_orders"
      TypeName     = "address"
      Fields       = [{ FieldName = "numbers", FieldType = "set<int>" }, { FieldName = "street", FieldType = "text" }]
    }
    error_message = "A type must have its keyspace, name and fields."
  }

  assert {
    condition     = keys(aws_cloudcontrolapi_resource.type) == ["address"] && keys(aws_cloudcontrolapi_resource.outer_type) == ["phone_book"] && aws_cloudcontrolapi_resource.type["address"].type_name == "AWS::Cassandra::Type" && aws_cloudcontrolapi_resource.outer_type["phone_book"].type_name == "AWS::Cassandra::Type"
    error_message = "A type that uses another one must be made after it."
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.outer_type["phone_book"].desired_state) == {
      KeyspaceName = "shop_dev_web_orders"
      TypeName     = "phone_book"
      Fields = [
        { FieldName = "home", FieldType = "frozen<address>" },
        { FieldName = "labels", FieldType = "frozen<map<text, frozen<list<text>>>>" },
        { FieldName = "old", FieldType = "list<frozen<set<frozen<address>>>>" },
        { FieldName = "places", FieldType = "map<text, frozen<address>>" },
      ]
    }
    error_message = "The outer type must reach AWS too."
  }

  assert {
    condition     = { for column in aws_keyspaces_table.this["people"].schema_definition[0].column : column.name => column.type } == { id = "uuid", ship_to = "frozen<address>", bill_to = "address" }
    error_message = "Columns must take the type, frozen and not."
  }
}

run "types_off_again" {
  command   = apply
  state_key = "types"

  variables {
    tables = {}
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.type) + length(aws_cloudcontrolapi_resource.outer_type) == 0 && length(aws_keyspaces_keyspace.this) == 1
    error_message = "The types go and the keyspace stays."
  }
}

run "types_in_the_keyspace_of_another_call" {
  command   = apply
  state_key = "types-added"

  variables {
    create_keyspace = false
    keyspace_name   = "shared"
    types           = { address = { city = "text" }, contact = { home = "frozen<address>" } }
    tables          = {}
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.type["address"].desired_state).KeyspaceName == "shared" && jsondecode(aws_cloudcontrolapi_resource.outer_type["contact"].desired_state).KeyspaceName == "shared"
    error_message = "The types must be in the keyspace that exists."
  }
}

run "type_name_upper" {
  command = plan

  variables {
    types = { Address = { city = "text" } }
  }

  expect_failures = [var.types]
}

run "type_name_49" {
  command = plan

  variables {
    types = { (join("", [for index in range(49) : "a"])) = { city = "text" } }
  }

  expect_failures = [var.types]
}

run "type_name_of_cassandra" {
  command = plan

  variables {
    types = { text = { city = "text" } }
  }

  expect_failures = [var.types]
}

run "type_name_list" {
  command = plan

  variables {
    types = { list = { city = "text" } }
  }

  expect_failures = [var.types]
}

run "type_without_fields" {
  command = plan

  variables {
    types = { address = {} }
  }

  expect_failures = [var.types]
}

run "type_field_upper" {
  command = plan

  variables {
    types = { address = { City = "text" } }
  }

  expect_failures = [var.types]
}

run "type_field_129" {
  command = plan

  variables {
    types = { address = { (join("", [for index in range(129) : "a"])) = "text" } }
  }

  expect_failures = [var.types]
}

run "type_field_counter" {
  command = plan

  variables {
    types = { address = { visits = "counter" } }
  }

  expect_failures = [var.types]
}

run "type_field_unknown" {
  command = plan

  variables {
    types = { address = { city = "frozen<town>" } }
  }

  expect_failures = [var.types]
}

run "type_field_not_frozen" {
  command = plan

  variables {
    types = { town = { name = "text" }, address = { city = "town" } }
  }

  expect_failures = [var.types]
}

run "type_field_collection_not_frozen" {
  command = plan

  variables {
    types = { address = { cities = "list<set<text>>" } }
  }

  expect_failures = [var.types]
}

run "type_field_open_bracket" {
  command = plan

  variables {
    types = { address = { cities = "frozen<list<text>" } }
  }

  expect_failures = [var.types]
}

run "type_field_extra_bracket" {
  command = plan

  variables {
    types = { address = { cities = "list<text>>" } }
  }

  expect_failures = [var.types]
}

run "type_too_deep" {
  command = plan

  variables {
    types = { a = { x = "text" }, b = { x = "frozen<a>" }, c = { x = "frozen<b>" } }
  }

  expect_failures = [var.types]
}

run "type_in_itself" {
  command = plan

  variables {
    types = { a = { x = "frozen<a>" } }
  }

  expect_failures = [var.types]
}

run "column_with_a_type_with_underscore" {
  command = plan

  variables {
    types  = { address = { city = "text" }, phone_book = { number = "text" } }
    tables = { people = { columns = { id = "uuid", book = "frozen<phone_book>" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "column_with_a_list_of_a_type" {
  command = plan

  variables {
    types  = { address = { city = "text" }, phone_book = { number = "text" } }
    tables = { people = { columns = { id = "uuid", all = "list<frozen<address>>" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "key_with_a_type" {
  command = plan

  variables {
    types  = { address = { city = "text" }, phone_book = { number = "text" } }
    tables = { people = { columns = { id = "address" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}

run "key_with_a_frozen_type" {
  command = plan

  variables {
    types  = { address = { city = "text" }, phone_book = { number = "text" } }
    tables = { people = { columns = { id = "frozen<address>" }, partition_key = ["id"] } }
  }

  expect_failures = [var.tables]
}
