variables {
  application   = "shop"
  environment   = "dev"
  name          = "orders"
  kms_key_arn   = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  partition_key = { name = "customer_id" }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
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

  mock_resource "aws_dynamodb_table" {
    defaults = {
      id         = "shop-dev-orders"
      arn        = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"
      stream_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-24T00:00:00.000"
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_dynamodb_table.this.name == "shop-dev-orders" && aws_dynamodb_table.this.billing_mode == "PAY_PER_REQUEST" && aws_dynamodb_table.this.hash_key == "customer_id" && aws_dynamodb_table.this.range_key == null && aws_dynamodb_table.this.table_class == "STANDARD" && [for item in aws_dynamodb_table.this.attribute : [item.name, item.type]] == [["customer_id", "S"]]
    error_message = "The table must have the rendered name, on-demand capacity and one text key."
  }

  assert {
    condition     = aws_dynamodb_table.this.deletion_protection_enabled && aws_dynamodb_table.this.point_in_time_recovery[0].enabled && aws_dynamodb_table.this.point_in_time_recovery[0].recovery_period_in_days == 35
    error_message = "Deletion protection and the backup must be on."
  }

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].enabled && aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && toset(keys(data.aws_kms_key.this)) == toset(["table"])
    error_message = "Your key must encrypt the table."
  }

  assert {
    condition     = aws_dynamodb_table.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The table must have the governance tags."
  }

  assert {
    condition     = !aws_dynamodb_table.this.stream_enabled && !aws_dynamodb_table.this.ttl[0].enabled && length(aws_dynamodb_table.this.global_secondary_index) == 0 && length(aws_dynamodb_table.this.local_secondary_index) == 0 && length(aws_dynamodb_table.this.replica) == 0 && length(aws_dynamodb_table.this.global_table_witness) == 0 && length(aws_dynamodb_table.this.import_table) == 0 && length(aws_dynamodb_table.this.on_demand_throughput) == 0 && aws_dynamodb_table.this.restore_source_table_arn == null && aws_dynamodb_table.this.restore_backup_arn == null && aws_dynamodb_table.this.restore_to_latest_time == null
    error_message = "Nothing optional is on."
  }

  assert {
    condition     = length(aws_dynamodb_resource_policy.this) == 0 && length(aws_dynamodb_resource_policy.stream) == 0 && length(aws_dynamodb_kinesis_streaming_destination.this) == 0 && length(aws_dynamodb_contributor_insights.this) == 0 && length(aws_appautoscaling_target.this) == 0 && length(aws_appautoscaling_policy.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0
    error_message = "No policy, scaling, insights, alarm or alert."
  }

  assert {
    condition     = output.id == "shop-dev-orders" && output.name == "shop-dev-orders" && output.arn == "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders" && output.stream_arn == null && output.stream_reader_policy_json == null && length(output.index_arns) == 0 && length(output.replica_arns) == 0 && length(output.replica_stream_arns) == 0
    error_message = "The outputs must name the table."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadItems", Effect = "Allow", Action = ["dynamodb:BatchGetItem", "dynamodb:ConditionCheckItem", "dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:PartiQLSelect", "dynamodb:Query", "dynamodb:Scan"], Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] }, { Sid = "KeyOfTable", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:aws:dynamodb:tableName" = "shop-dev-orders" } } }] }
    error_message = "The reader reads this table only, and uses the key only for it."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "WriteItems", Effect = "Allow", Action = ["dynamodb:BatchWriteItem", "dynamodb:ConditionCheckItem", "dynamodb:DeleteItem", "dynamodb:DescribeTable", "dynamodb:PartiQLDelete", "dynamodb:PartiQLInsert", "dynamodb:PartiQLUpdate", "dynamodb:PutItem", "dynamodb:UpdateItem"], Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] }, { Sid = "KeyOfTable", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:aws:dynamodb:tableName" = "shop-dev-orders" } } }] }
    error_message = "The writer writes to this table only."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                   = null
    table_name             = null
    sort_key               = null
    global_indexes         = null
    local_indexes          = null
    capacity               = null
    table_class            = null
    ttl                    = null
    deletion_protection    = null
    point_in_time_recovery = null
    encryption             = null
    replicas               = null
    strong_consistency     = null
    stream                 = null
    kinesis_stream         = null
    import_from_s3         = null
    restore                = null
    reader_arns            = null
    writer_arns            = null
    policy_statements      = null
    contributor_insights   = null
    alarms                 = null
    alerts                 = null
    items                  = null
  }

  assert {
    condition     = aws_dynamodb_table.this.billing_mode == "PAY_PER_REQUEST" && aws_dynamodb_table.this.deletion_protection_enabled && aws_dynamodb_table.this.point_in_time_recovery[0].enabled && aws_dynamodb_table.this.table_class == "STANDARD" && length(aws_dynamodb_resource_policy.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    partition_key          = { name = "customer_id", type = null }
    sort_key               = { name = "created_at", type = null }
    global_indexes         = { by-state = { partition_keys = [{ name = "state", type = null }], sort_keys = null, attributes = null, read_units = null, write_units = null, max_read_units = null, max_write_units = null } }
    capacity               = { mode = null, max_read_units = null, max_write_units = null, read = null, write = null }
    point_in_time_recovery = { enabled = null, days = null }
    ttl                    = { attribute_name = "ends_at", enabled = null }
    stream                 = { view_type = null, reader_arns = null }
    contributor_insights   = { enabled = null, mode = null, indexes = null }
    alarms                 = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_dynamodb_table.this.billing_mode == "PAY_PER_REQUEST" && aws_dynamodb_table.this.stream_view_type == "NEW_AND_OLD_IMAGES" && aws_dynamodb_table.this.ttl[0].enabled && aws_dynamodb_table.this.point_in_time_recovery[0].recovery_period_in_days == 35 && one(aws_dynamodb_table.this.global_secondary_index).projection_type == "ALL" && length(aws_dynamodb_contributor_insights.this) == 0
    error_message = "null fields must use the defaults."
  }
}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    table_name             = "Orders_v2.main"
    tags                   = { Team = "orders", Environment = "wrong" }
    sort_key               = { name = "created_at", type = "N" }
    capacity               = { max_read_units = 500, max_write_units = 100 }
    table_class            = "STANDARD_INFREQUENT_ACCESS"
    ttl                    = { attribute_name = "ends_at" }
    deletion_protection    = false
    point_in_time_recovery = { days = 7 }

    global_indexes = {
      by-state = {
        partition_keys  = [{ name = "state" }, { name = "country" }]
        sort_keys       = [{ name = "created_at", type = "N" }, { name = "total", type = "N" }]
        attributes      = ["email", "city"]
        max_read_units  = 50
        max_write_units = 60
      }

      keys-only = { partition_keys = [{ name = "photo", type = "B" }], attributes = [] }
    }

    local_indexes = {
      by-total       = { sort_key = { name = "total", type = "N" } }
      by-state-local = { sort_key = { name = "state" }, attributes = ["zip", "city"] }
    }
  }

  assert {
    condition     = aws_dynamodb_table.this.name == "Orders_v2.main" && aws_dynamodb_table.this.tags["Name"] == "shop-dev-orders" && aws_dynamodb_table.this.tags["Team"] == "orders" && aws_dynamodb_table.this.tags["Environment"] == "dev" && aws_dynamodb_table.this.range_key == "created_at" && aws_dynamodb_table.this.table_class == "STANDARD_INFREQUENT_ACCESS" && !aws_dynamodb_table.this.deletion_protection_enabled && aws_dynamodb_table.this.point_in_time_recovery[0].recovery_period_in_days == 7 && aws_dynamodb_table.this.ttl[0].enabled && aws_dynamodb_table.this.ttl[0].attribute_name == "ends_at"
    error_message = "The settings must reach the table."
  }

  assert {
    condition     = { for item in aws_dynamodb_table.this.attribute : item.name => item.type } == { customer_id = "S", created_at = "N", state = "S", country = "S", total = "N", photo = "B" }
    error_message = "Every key attribute exists once, and no other."
  }

  assert {
    condition     = aws_dynamodb_table.this.on_demand_throughput[0].max_read_request_units == 500 && aws_dynamodb_table.this.on_demand_throughput[0].max_write_request_units == 100
    error_message = "The limits must reach the table."
  }

  assert {
    condition     = [for index in aws_dynamodb_table.this.global_secondary_index : [for key in index.key_schema : "${key.key_type} ${key.attribute_name}"] if index.name == "by-state"] == [["HASH state", "HASH country", "RANGE created_at", "RANGE total"]]
    error_message = "The keys of an index keep their order, partition keys first."
  }

  assert {
    condition     = { for index in aws_dynamodb_table.this.global_secondary_index : index.name => index.projection_type } == { by-state = "INCLUDE", keys-only = "KEYS_ONLY" } && one([for index in aws_dynamodb_table.this.global_secondary_index : index.non_key_attributes if index.name == "by-state"]) == toset(["city", "email"])
    error_message = "attributes decides what a global index copies."
  }

  assert {
    condition     = one([for index in aws_dynamodb_table.this.global_secondary_index : [index.on_demand_throughput[0].max_read_request_units, index.on_demand_throughput[0].max_write_request_units] if index.name == "by-state"]) == [50, 60]
    error_message = "The limits must reach the index."
  }

  assert {
    condition     = { for index in aws_dynamodb_table.this.local_secondary_index : index.name => [index.range_key, index.projection_type] } == { by-total = ["total", "ALL"], by-state-local = ["state", "INCLUDE"] } && one([for index in aws_dynamodb_table.this.local_secondary_index : index.non_key_attributes if index.name == "by-state-local"]) == tolist(["city", "zip"])
    error_message = "The local indexes must have their sort key."
  }

  assert {
    condition     = output.index_arns == tomap({ by-state = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/index/by-state", keys-only = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/index/keys-only", by-total = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/index/by-total", by-state-local = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/index/by-state-local" }) && jsondecode(output.reader_policy_json).Statement[0].Resource == ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/index/*"] && jsondecode(output.writer_policy_json).Statement[0].Resource == ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"]
    error_message = "A reader may also use the indexes."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[1].Condition.StringEquals["kms:EncryptionContext:aws:dynamodb:tableName"] == "Orders_v2.main"
    error_message = "The key condition uses the real name of the table."
  }
}

run "ttl_off" {
  command   = apply
  state_key = "ttl_off"

  variables {
    ttl = { attribute_name = "ends_at", enabled = false }
  }

  assert {
    condition     = !aws_dynamodb_table.this.ttl[0].enabled && aws_dynamodb_table.this.ttl[0].attribute_name == "ends_at"
    error_message = "AWS needs the attribute to turn it off."
  }
}

run "backup_off" {
  command   = apply
  state_key = "backup_off"

  variables {
    point_in_time_recovery = { enabled = false }
  }

  assert {
    condition     = !aws_dynamodb_table.this.point_in_time_recovery[0].enabled
    error_message = "The backup can be off."
  }
}

run "limits_removed" {
  command   = apply
  state_key = "limits_removed"

  variables {
    capacity = { max_read_units = -1 }
  }

  assert {
    condition     = aws_dynamodb_table.this.on_demand_throughput[0].max_read_request_units == -1
    error_message = "-1 takes the limit away."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    replicas    = { eu-west-1 = {} }
  }

  assert {
    condition     = !aws_dynamodb_table.this.server_side_encryption[0].enabled && length(data.aws_kms_key.this) == 0 && length(jsondecode(output.reader_policy_json).Statement) == 1 && length(aws_dynamodb_table.this.replica) == 1
    error_message = "aws_key needs no key and no KMS right."
  }
}

run "provisioned" {
  command   = apply
  state_key = "mode"

  variables {
    capacity = {
      mode  = "provisioned"
      read  = { min = 5, max = 100 }
      write = { min = 2, max = 50, target_percent = 60 }
    }

    global_indexes = { by-state = { partition_keys = [{ name = "state" }], read_units = 5, write_units = 6 } }
    alarms         = { create = true, thresholds = { read_capacity = 80 } }
  }

  assert {
    condition     = aws_dynamodb_table.this.billing_mode == "PROVISIONED" && aws_dynamodb_table.this.read_capacity == 5 && aws_dynamodb_table.this.write_capacity == 2 && one(aws_dynamodb_table.this.global_secondary_index).read_capacity == 5 && one(aws_dynamodb_table.this.global_secondary_index).write_capacity == 6 && length(aws_dynamodb_table.this.on_demand_throughput) == 0
    error_message = "The table starts with min, and the index has its fixed numbers."
  }

  assert {
    condition     = { for key, target in aws_appautoscaling_target.this : key => [target.resource_id, target.scalable_dimension, target.min_capacity, target.max_capacity, target.service_namespace] } == { read = ["table/shop-dev-orders", "dynamodb:table:ReadCapacityUnits", 5, 100, "dynamodb"], write = ["table/shop-dev-orders", "dynamodb:table:WriteCapacityUnits", 2, 50, "dynamodb"] } && aws_appautoscaling_target.this["read"].tags["Name"] == "shop-dev-orders"
    error_message = "Both directions scale between min and max."
  }

  assert {
    condition     = { for key, policy in aws_appautoscaling_policy.this : key => [policy.name, policy.policy_type, policy.target_tracking_scaling_policy_configuration[0].target_value, policy.target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type] } == { read = ["shop-dev-orders-dynamodb-read", "TargetTrackingScaling", 70, "DynamoDBReadCapacityUtilization"], write = ["shop-dev-orders-dynamodb-write", "TargetTrackingScaling", 60, "DynamoDBWriteCapacityUtilization"] }
    error_message = "The policies keep the wanted load."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["read_throttles", "write_throttles", "system_errors", "index_read_throttles", "index_write_throttles", "read_capacity", "write_capacity"]) && local.alarms["read_capacity"].threshold == 80 && local.alarms["write_capacity"].threshold == 90 && local.alarms["read_capacity"].metric_queries["percent"].expression == "used / 300 / 100 * 100" && local.alarms["write_capacity"].metric_queries["used"].metric_name == "ConsumedWriteCapacityUnits"
    error_message = "The capacity alarms compare with max."
  }
}

run "schedules" {
  command   = apply
  state_key = "mode"

  variables {
    capacity = {
      mode  = "provisioned"
      read  = { min = 5, max = 100, schedules = { morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 50, max = 400 }, night = { expression = "cron(0 20 * * ? *)", min = 1, max = 10 } } }
      write = { min = 2, max = 50 }
    }
    alarms = { create = true }
  }

  assert {
    condition     = { for key, action in aws_appautoscaling_scheduled_action.this : key => [action.name, action.schedule, action.timezone, tostring(action.scalable_target_action[0].min_capacity), tostring(action.scalable_target_action[0].max_capacity)] } == { "read/morning" = ["shop-dev-orders-dynamodb-read-morning", "cron(0 7 ? * MON-FRI *)", "Europe/Berlin", "50", "400"], "read/night" = ["shop-dev-orders-dynamodb-read-night", "cron(0 20 * * ? *)", "UTC", "1", "10"] }
    error_message = "The schedules must set their own limits."
  }

  assert {
    condition     = aws_appautoscaling_target.this["read"].min_capacity == 5 && aws_appautoscaling_target.this["read"].max_capacity == 100 && aws_appautoscaling_scheduled_action.this["read/morning"].scalable_dimension == "dynamodb:table:ReadCapacityUnits"
    error_message = "The normal limits must stay."
  }

  assert {
    condition     = strcontains(jsonencode(local.capacity_alarms), "used / 300 / 400 * 100") && strcontains(jsonencode(local.capacity_alarms), "used / 300 / 50 * 100")
    error_message = "The alarm must compare with the highest max, also of a schedule."
  }
}

run "back_to_on_demand" {
  command   = apply
  state_key = "mode"

  assert {
    condition     = aws_dynamodb_table.this.billing_mode == "PAY_PER_REQUEST" && length(aws_appautoscaling_target.this) + length(aws_appautoscaling_policy.this) + length(aws_appautoscaling_scheduled_action.this) == 0 && length(output.alarm_arns) == 0 && aws_dynamodb_table.this.arn == run.provisioned.arn
    error_message = "The scaling goes and the table stays."
  }
}

run "replicas" {
  command   = apply
  state_key = "replicas"

  variables {
    replicas = {
      eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      eu-west-2 = { kms_key_arn = "arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333", deletion_protection = false, point_in_time_recovery = false }
    }

    reader_arns = { reports = "arn:aws:iam::444455556666:role/reports" }
    alarms      = { create = true }
  }

  assert {
    condition     = { for replica in aws_dynamodb_table.this.replica : replica.region_name => [replica.kms_key_arn, replica.deletion_protection_enabled, replica.point_in_time_recovery, replica.consistency_mode, replica.propagate_tags] } == { eu-west-1 = ["arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222", true, true, "EVENTUAL", true], eu-west-2 = ["arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333", false, false, "EVENTUAL", true] }
    error_message = "Each copy has its own key and protection."
  }

  assert {
    condition     = aws_dynamodb_table.this.stream_enabled && aws_dynamodb_table.this.stream_view_type == "NEW_AND_OLD_IMAGES" && length(aws_dynamodb_table.this.global_table_witness) == 0 && output.stream_arn != null
    error_message = "AWS needs the stream for the copies."
  }

  assert {
    condition     = output.replica_arns == tomap({ eu-west-1 = "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-dev-orders", eu-west-2 = "arn:aws:dynamodb:eu-west-2:111122223333:table/shop-dev-orders" }) && toset(keys(output.replica_stream_arns)) == toset(["eu-west-1", "eu-west-2"]) && toset(keys(data.aws_kms_key.this)) == toset(["table", "eu-west-1", "eu-west-2"]) && data.aws_kms_key.this["eu-west-1"].region == "eu-west-1"
    error_message = "The copies have outputs, and their keys are checked."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[0].Resource == ["arn:aws:dynamodb:eu-west-1:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:eu-west-2:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] && toset(jsondecode(output.reader_policy_json).Statement[1].Resource) == toset(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222", "arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333"])
    error_message = "A reader may read every copy."
  }

  assert {
    condition     = { for place, policy in aws_dynamodb_resource_policy.this : place => [policy.resource_arn, jsondecode(policy.policy).Statement[0].Resource[0]] } == { table = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"], eu-west-1 = ["arn:aws:dynamodb:eu-west-1:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-dev-orders"], eu-west-2 = ["arn:aws:dynamodb:eu-west-2:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:eu-west-2:111122223333:table/shop-dev-orders"] } && aws_dynamodb_resource_policy.this["eu-west-1"].region == "eu-west-1"
    error_message = "AWS does not copy the policy, so every copy gets its own."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "replication_delay")
    error_message = "Copies have an alarm for the delay."
  }
}

run "replicas_removed" {
  command   = apply
  state_key = "replicas"

  assert {
    condition     = length(aws_dynamodb_table.this.replica) == 0 && !aws_dynamodb_table.this.stream_enabled && length(aws_dynamodb_resource_policy.this) == 0 && aws_dynamodb_table.this.arn == run.replicas.arn
    error_message = "The copies go and the table stays."
  }
}

run "strong_three_replicas" {
  command   = apply
  state_key = "strong_three_replicas"

  variables {
    replicas = {
      eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      eu-west-2 = { kms_key_arn = "arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333", deletion_protection = false, point_in_time_recovery = false }
    }
    strong_consistency = {}
    alarms             = { create = true }
  }

  assert {
    condition     = alltrue([for replica in aws_dynamodb_table.this.replica : replica.consistency_mode == "STRONG"]) && length(aws_dynamodb_table.this.global_table_witness) == 0 && !aws_dynamodb_table.this.stream_enabled && !contains(keys(output.alarm_arns), "replication_delay")
    error_message = "Strong copies need no stream, and AWS has no delay metric for them."
  }
}

run "strong_with_witness" {
  command   = apply
  state_key = "strong_with_witness"

  variables {
    replicas           = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    strong_consistency = { witness_region = "eu-west-2" }
    stream             = { view_type = "KEYS_ONLY" }
  }

  assert {
    condition     = one(aws_dynamodb_table.this.replica).consistency_mode == "STRONG" && aws_dynamodb_table.this.global_table_witness[0].region_name == "eu-west-2" && aws_dynamodb_table.this.stream_view_type == "KEYS_ONLY"
    error_message = "One copy and a witness."
  }
}

run "streams" {
  command   = apply
  state_key = "streams"

  variables {
    stream         = { view_type = "NEW_IMAGE", reader_arns = { partner = "arn:aws:iam::444455556666:role/loader" } }
    kinesis_stream = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes", time_precision = "MICROSECOND" }
    alarms         = { create = true }
  }

  assert {
    condition     = aws_dynamodb_table.this.stream_enabled && aws_dynamodb_table.this.stream_view_type == "NEW_IMAGE" && output.stream_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-24T00:00:00.000"
    error_message = "The stream must be on."
  }

  assert {
    condition     = aws_dynamodb_resource_policy.stream[0].resource_arn == output.stream_arn && jsondecode(aws_dynamodb_resource_policy.stream[0].policy).Statement[0] == { Sid = "ReadStream", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/loader"] }, Action = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"], Resource = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-24T00:00:00.000" } && length(aws_dynamodb_resource_policy.this) == 0
    error_message = "The other account may only read the stream."
  }

  assert {
    condition     = jsondecode(output.stream_reader_policy_json).Statement[0].Resource == output.stream_arn && jsondecode(output.stream_reader_policy_json).Statement[1] == { Sid = "FindStream", Effect = "Allow", Action = ["dynamodb:ListStreams"], Resource = "*" } && jsondecode(output.stream_reader_policy_json).Statement[2].Resource == ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
    error_message = "The stream policy names the stream and the key."
  }

  assert {
    condition     = aws_dynamodb_kinesis_streaming_destination.this[0].stream_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/changes" && aws_dynamodb_kinesis_streaming_destination.this[0].table_name == "shop-dev-orders" && aws_dynamodb_kinesis_streaming_destination.this[0].approximate_creation_date_time_precision == "MICROSECOND" && contains(keys(output.alarm_arns), "kinesis_delay")
    error_message = "Changes also go to Kinesis."
  }
}

run "streams_off" {
  command   = apply
  state_key = "streams"

  assert {
    condition     = !aws_dynamodb_table.this.stream_enabled && length(aws_dynamodb_resource_policy.stream) == 0 && length(aws_dynamodb_kinesis_streaming_destination.this) == 0
    error_message = "The streams go."
  }
}

run "import_from_s3" {
  command   = apply
  state_key = "import"

  variables {
    import_from_s3 = { bucket = "shop-imports", key_prefix = "orders/", bucket_owner = "444455556666", format = "CSV", compression = "GZIP", csv_delimiter = ";" }
  }

  assert {
    condition     = aws_dynamodb_table.this.import_table[0].input_format == "CSV" && aws_dynamodb_table.this.import_table[0].input_compression_type == "GZIP" && aws_dynamodb_table.this.import_table[0].input_format_options[0].csv[0].delimiter == ";" && aws_dynamodb_table.this.import_table[0].s3_bucket_source[0].bucket == "shop-imports" && aws_dynamodb_table.this.import_table[0].s3_bucket_source[0].key_prefix == "orders/" && aws_dynamodb_table.this.import_table[0].s3_bucket_source[0].bucket_owner == "444455556666"
    error_message = "The table is filled from S3."
  }
}

run "import_removed" {
  command   = apply
  state_key = "import"

  assert {
    condition     = length(aws_dynamodb_table.this.import_table) == 1 && aws_dynamodb_table.this.arn == run.import_from_s3.arn
    error_message = "Removing the input later must not touch the table."
  }
}

run "import_json" {
  command   = apply
  state_key = "import_json"

  variables {
    import_from_s3 = { bucket = "shop-imports" }
  }

  assert {
    condition     = aws_dynamodb_table.this.import_table[0].input_format == "DYNAMODB_JSON" && aws_dynamodb_table.this.import_table[0].input_compression_type == "NONE" && length(aws_dynamodb_table.this.import_table[0].input_format_options) == 0
    error_message = "JSON needs no options."
  }
}

run "restore_newest" {
  command   = apply
  state_key = "restore"

  variables {
    restore = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders" }
  }

  assert {
    condition     = aws_dynamodb_table.this.restore_source_table_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders" && aws_dynamodb_table.this.restore_to_latest_time && aws_dynamodb_table.this.restore_date_time == null
    error_message = "Without a time the newest state is restored."
  }
}

run "restore_removed" {
  command   = apply
  state_key = "restore"

  assert {
    condition     = aws_dynamodb_table.this.restore_source_table_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders" && aws_dynamodb_table.this.arn == run.restore_newest.arn
    error_message = "Removing the input later must not touch the table."
  }
}

run "restore_time" {
  command   = apply
  state_key = "restore_time"

  variables {
    restore = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", date_time = "2026-12-01T08:00:00Z" }
  }

  assert {
    condition     = aws_dynamodb_table.this.restore_date_time == "2026-12-01T08:00:00Z" && aws_dynamodb_table.this.restore_to_latest_time == null
    error_message = "The given time is restored."
  }
}

run "restore_backup" {
  command   = apply
  state_key = "restore_backup"

  variables {
    restore = { backup_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/backup/01700000000000-a1b2c3d4" }
  }

  assert {
    condition     = aws_dynamodb_table.this.restore_backup_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/backup/01700000000000-a1b2c3d4" && aws_dynamodb_table.this.restore_to_latest_time == null && aws_dynamodb_table.this.restore_source_table_arn == null
    error_message = "A backup is restored."
  }
}

run "access" {
  command   = apply
  state_key = "access"

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state" }] } }
    reader_arns    = { reports = "arn:aws:iam::444455556666:role/reports", again = "arn:aws:iam::444455556666:role/reports" }
    writer_arns    = { loader = "arn:aws:iam::444455556666:root" }

    policy_statements = {
      Organization = {
        actions    = ["dynamodb:GetItem"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [
          { test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] },
          { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["reports"] },
        ]
      }

      Redshift = {
        actions    = ["dynamodb:DescribeTable", "dynamodb:ExportTableToPointInTime"]
        principals = [{ type = "Service", identifiers = ["redshift.amazonaws.com"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }

      NoDelete = { effect = "Deny", actions = ["dynamodb:DeleteTable"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }] }
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement : statement.Sid] == ["ReadItems", "WriteItems", "NoDelete", "Organization", "Redshift"] && jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement[0].Principal == { AWS = ["arn:aws:iam::444455556666:role/reports"] } && jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement[0].Resource == ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/index/*"] && jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement[1].Resource == ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"]
    error_message = "Readers and writers get their own statement."
  }

  assert {
    condition     = jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement[3].Condition == { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"], "aws:PrincipalTag/Team" = ["reports"] } } && !can(jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement[2].Condition) && jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement[4].Principal == { Service = ["redshift.amazonaws.com"] }
    error_message = "Conditions with the same test are joined."
  }
}

run "access_removed" {
  command   = apply
  state_key = "access"

  assert {
    condition     = length(aws_dynamodb_resource_policy.this) == 0
    error_message = "The policy goes."
  }
}

run "insights" {
  command   = apply
  state_key = "insights"

  variables {
    global_indexes       = { by-state = { partition_keys = [{ name = "state" }] }, table = { partition_keys = [{ name = "state" }] } }
    contributor_insights = { enabled = true, mode = "ACCESSED_AND_THROTTLED_KEYS", indexes = ["by-state", "table"] }
  }

  assert {
    condition     = { for key, insight in aws_dynamodb_contributor_insights.this : key => "${insight.table_name} ${insight.index_name == null ? "-" : insight.index_name} ${insight.mode}" } == { table = "shop-dev-orders - ACCESSED_AND_THROTTLED_KEYS", "index/by-state" = "shop-dev-orders by-state ACCESSED_AND_THROTTLED_KEYS", "index/table" = "shop-dev-orders table ACCESSED_AND_THROTTLED_KEYS" }
    error_message = "The table and the named indexes are watched."
  }
}

run "insights_off" {
  command   = apply
  state_key = "insights"

  variables {
    contributor_insights = { indexes = [] }
  }

  assert {
    condition     = length(aws_dynamodb_contributor_insights.this) == 0
    error_message = "They go again."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["system_errors"], thresholds = { write_throttles = 20 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["read_throttles", "write_throttles"]) && local.alarms["write_throttles"].threshold == 20 && local.alarms["read_throttles"].threshold == 1
    error_message = "Single alarms can be off or changed."
  }

  assert {
    condition     = local.alarms["read_throttles"].metric_queries["total"].expression == "SELECT SUM(ReadThrottleEvents) FROM SCHEMA(\"AWS/DynamoDB\", TableName) WHERE TableName = 'shop-dev-orders'" && local.alarms["read_throttles"].metric_queries["total"].period == 300 && local.alarms["read_throttles"].treat_missing_data == "notBreaching" && local.alarms["read_throttles"].datapoints_to_alarm == 2
    error_message = "The alarm watches this table only."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "The alarms go."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    tags = { Team = "orders" }

    alerts = {
      problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      all      = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["changed", "deleted"], enabled = false }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["problems"].name == "shop-dev-orders-dynamodb-problems" && aws_cloudwatch_event_rule.alert["problems"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["all"].tags["Name"] == "shop-dev-orders-dynamodb-all" && aws_cloudwatch_event_rule.alert["all"].event_bus_name == "default" && aws_cloudwatch_event_target.alert["all"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["all"].rule == "shop-dev-orders-dynamodb-all"
    error_message = "Each alert is a rule to the topic."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern) == { source = ["aws.dynamodb"], "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventSource = ["dynamodb.amazonaws.com"], errorCode = [{ exists = false }], "$or" = [{ eventName = ["UpdateTable", "UpdateTimeToLive"], requestParameters = { tableName = ["shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] } }, { eventName = ["DeleteTable"], requestParameters = { tableName = ["shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] } }] } }
    error_message = "The rule takes calls with the name and with the ARN."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["problems"].event_pattern).detail["$or"] == [{ eventName = ["UpdateContinuousBackups"], requestParameters = { tableName = ["shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] } }, { eventName = ["DeleteTable"], requestParameters = { tableName = ["shop-dev-orders", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] } }, { eventName = ["DeleteResourcePolicy", "PutResourcePolicy"], requestParameters = { resourceArn = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"] } }]
    error_message = "changed is not in the default."
  }
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "The alerts go."
  }
}

run "refuse_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "refuse_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuse_name" {
  command = plan

  variables {
    name = "orders_"
  }

  expect_failures = [var.name]
}

run "refuse_long_name" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "refuse_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "refuse_tags_key" {
  command = plan

  variables {
    tags = { "a?b" = "x" }
  }

  expect_failures = [var.tags]
}

run "refuse_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "refuse_table_name" {
  command = plan

  variables {
    table_name = "a b"
  }

  expect_failures = [var.table_name]
}

run "refuse_partition_key_type" {
  command = plan

  variables {
    partition_key = { name = "a", type = "X" }
  }

  expect_failures = [var.partition_key]
}

run "refuse_partition_key_name" {
  command = plan

  variables {
    partition_key = { name = "" }
  }

  expect_failures = [var.partition_key]
}

run "refuse_sort_key_same" {
  command = plan

  variables {
    sort_key = { name = "customer_id" }
  }

  expect_failures = [var.sort_key]
}

run "refuse_sort_key_type" {
  command = plan

  variables {
    sort_key = { name = "a", type = "BOOL" }
  }

  expect_failures = [var.sort_key]
}

run "refuse_index_name" {
  command = plan

  variables {
    global_indexes = { "a b" = { partition_keys = [{ name = "state" }] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_null" {
  command = plan

  variables {
    global_indexes = { by-state = null }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_count" {
  command = plan

  variables {
    global_indexes = { for number in range(21) : "index${number}" => { partition_keys = [{ name = "state" }] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_no_key" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_five_keys" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [for name in ["a", "b", "c", "d", "e"] : { name = name }] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_key_twice" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], sort_keys = [{ name = "state" }] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_key_type" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state", type = "M" }] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_units_on_demand" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], read_units = 1, write_units = 1 } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_limit_zero" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], max_read_units = 0, max_write_units = 5 } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_units_missing" {
  command = plan

  variables {
    capacity       = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2 } }
    global_indexes = { by-state = { partition_keys = [{ name = "state" }] } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_limit_provisioned" {
  command = plan

  variables {
    capacity       = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2 } }
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], read_units = 1, write_units = 1, max_read_units = 5, max_write_units = 5 } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_index_one_limit" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], max_read_units = 5 } }
  }

  expect_failures = [var.global_indexes]
}

run "refuse_local_without_sort_key" {
  command = plan

  variables {
    local_indexes = { by-total = { sort_key = { name = "total" } } }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_local_name_twice" {
  command = plan

  variables {
    sort_key       = { name = "created_at" }
    global_indexes = { by-state = { partition_keys = [{ name = "state" }] } }
    local_indexes  = { by-state = { sort_key = { name = "total" } } }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_local_count" {
  command = plan

  variables {
    sort_key      = { name = "created_at" }
    local_indexes = { for number in range(6) : "index${number}" => { sort_key = { name = "total" } } }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_local_key" {
  command = plan

  variables {
    sort_key      = { name = "created_at" }
    local_indexes = { by-total = { sort_key = { name = "customer_id" } } }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_local_null" {
  command = plan

  variables {
    sort_key      = { name = "created_at" }
    local_indexes = { by-total = null }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_two_types" {
  command = plan

  variables {
    sort_key      = { name = "created_at" }
    local_indexes = { by-total = { sort_key = { name = "created_at", type = "N" } } }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_too_many_attributes" {
  command = plan

  variables {
    global_indexes = { by-state = { partition_keys = [{ name = "state" }], attributes = [for number in range(101) : "a${number}"] } }
  }

  expect_failures = [var.local_indexes]
}

run "refuse_capacity_mode" {
  command = plan

  variables {
    capacity = { mode = "PROVISIONED" }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_missing" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_on_demand" {
  command = plan

  variables {
    capacity = { read = { min = 1, max = 2 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_range" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 5, max = 2 }, write = { min = 1, max = 2 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_target" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2, target_percent = 95 }, write = { min = 1, max = 2 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_limit" {
  command = plan

  variables {
    capacity = { max_read_units = 0 }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_limit_provisioned" {
  command = plan

  variables {
    capacity = { mode = "provisioned", max_read_units = 5, read = { min = 1, max = 2 }, write = { min = 1, max = 2 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_table_class" {
  command = plan

  variables {
    table_class = "CHEAP"
  }

  expect_failures = [var.table_class]
}

run "refuse_ttl" {
  command = plan

  variables {
    ttl = { attribute_name = "" }
  }

  expect_failures = [var.ttl]
}

run "refuse_backup_days" {
  command = plan

  variables {
    point_in_time_recovery = { days = 36 }
  }

  expect_failures = [var.point_in_time_recovery]
}

run "refuse_encryption" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "refuse_kms_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuse_kms_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuse_kms_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuse_replica_region" {
  command = plan

  variables {
    replicas = { ireland = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
  }

  expect_failures = [var.replicas]
}

run "refuse_replica_key_missing" {
  command = plan

  variables {
    replicas = { eu-west-1 = {} }
  }

  expect_failures = [var.replicas]
}

run "refuse_replica_key_region" {
  command = plan

  variables {
    replicas = { eu-west-2 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
  }

  expect_failures = [var.replicas]
}

run "refuse_replica_provisioned" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2 } }
    replicas = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
  }

  expect_failures = [var.replicas]
}

run "refuse_replica_own_region" {
  command = plan

  variables {
    replicas = { us-east-1 = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_witness_own_region" {
  command = plan

  variables {
    replicas           = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    strong_consistency = { witness_region = "us-east-1" }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_strong_one_copy" {
  command = plan

  variables {
    replicas           = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    strong_consistency = {}
  }

  expect_failures = [var.strong_consistency]
}

run "refuse_strong_too_many" {
  command = plan

  variables {
    replicas = {
      eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      eu-west-2 = { kms_key_arn = "arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333", deletion_protection = false, point_in_time_recovery = false }
    }
    strong_consistency = { witness_region = "eu-central-1" }
  }

  expect_failures = [var.strong_consistency]
}

run "refuse_strong_alone" {
  command = plan

  variables {
    strong_consistency = {}
  }

  expect_failures = [var.strong_consistency]
}

run "refuse_witness_is_replica" {
  command = plan

  variables {
    replicas           = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    strong_consistency = { witness_region = "eu-west-1" }
  }

  expect_failures = [var.strong_consistency]
}

run "refuse_strong_ttl" {
  command = plan

  variables {
    replicas = {
      eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      eu-west-2 = { kms_key_arn = "arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333", deletion_protection = false, point_in_time_recovery = false }
    }
    strong_consistency = {}
    ttl                = { attribute_name = "ends_at" }
  }

  expect_failures = [var.strong_consistency]
}

run "refuse_strong_local" {
  command = plan

  variables {
    replicas = {
      eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      eu-west-2 = { kms_key_arn = "arn:aws:kms:eu-west-2:111122223333:key/33333333-3333-4333-8333-333333333333", deletion_protection = false, point_in_time_recovery = false }
    }
    sort_key           = { name = "created_at" }
    strong_consistency = {}
    local_indexes      = { by-total = { sort_key = { name = "total" } } }
  }

  expect_failures = [var.strong_consistency]
}

run "refuse_stream_view" {
  command = plan

  variables {
    stream = { view_type = "ALL" }
  }

  expect_failures = [var.stream]
}

run "refuse_stream_view_replicas" {
  command = plan

  variables {
    replicas = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    stream   = { view_type = "KEYS_ONLY" }
  }

  expect_failures = [var.stream]
}

run "refuse_stream_reader" {
  command = plan

  variables {
    stream = { reader_arns = { all = "*" } }
  }

  expect_failures = [var.stream]
}

run "refuse_kinesis_arn" {
  command = plan

  variables {
    kinesis_stream = { arn = "changes" }
  }

  expect_failures = [var.kinesis_stream]
}

run "refuse_kinesis_precision" {
  command = plan

  variables {
    kinesis_stream = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes", time_precision = "SECOND" }
  }

  expect_failures = [var.kinesis_stream]
}

run "refuse_import_bucket" {
  command = plan

  variables {
    import_from_s3 = { bucket = "arn:aws:s3:::shop" }
  }

  expect_failures = [var.import_from_s3]
}

run "refuse_import_owner" {
  command = plan

  variables {
    import_from_s3 = { bucket = "shop-imports", bucket_owner = "me" }
  }

  expect_failures = [var.import_from_s3]
}

run "refuse_import_format" {
  command = plan

  variables {
    import_from_s3 = { bucket = "shop-imports", format = "JSON" }
  }

  expect_failures = [var.import_from_s3]
}

run "refuse_import_local" {
  command = plan

  variables {
    sort_key       = { name = "created_at" }
    import_from_s3 = { bucket = "shop-imports" }
    local_indexes  = { by-total = { sort_key = { name = "total" } } }
  }

  expect_failures = [var.import_from_s3]
}

run "refuse_import_and_restore" {
  command = plan

  variables {
    import_from_s3 = { bucket = "shop-imports" }
    restore        = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders" }
  }

  expect_failures = [var.import_from_s3]
}

run "refuse_restore_empty" {
  command = plan

  variables {
    restore = {}
  }

  expect_failures = [var.restore]
}

run "refuse_restore_time_with_backup" {
  command = plan

  variables {
    restore = { backup_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/backup/01700000000000-a1b2c3d4", date_time = "2026-12-01T08:00:00Z" }
  }

  expect_failures = [var.restore]
}

run "refuse_restore_arn" {
  command = plan

  variables {
    restore = { table_arn = "orders" }
  }

  expect_failures = [var.restore]
}

run "refuse_restore_time_format" {
  command = plan

  variables {
    restore = { table_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", date_time = "yesterday" }
  }

  expect_failures = [var.restore]
}

run "refuse_reader_star" {
  command = plan

  variables {
    reader_arns = { all = "*" }
  }

  expect_failures = [var.reader_arns]
}

run "refuse_writer_star" {
  command = plan

  variables {
    writer_arns = { all = "*" }
  }

  expect_failures = [var.writer_arns]
}

run "refuse_statement_label" {
  command = plan

  variables {
    policy_statements = { ReadItems = { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/reports"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_action" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["s3:GetObject"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/reports"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_wildcard" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:*"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/reports"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_public" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_public_condition" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["*"] }], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgID", values = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_deny_all" {
  command = plan

  variables {
    policy_statements = { Own = { effect = "Deny", actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_service" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "Service", identifiers = ["redshift.amazonaws.com"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_principal" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "Federated", identifiers = ["x"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_statement_condition_empty" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/reports"] }], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = [] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuse_long_policy" {
  command = plan

  variables {
    policy_statements = { for number in range(150) : "Own${number}" => { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/reports"] }] } }
  }

  expect_failures = [aws_dynamodb_resource_policy.this]
}

run "refuse_insights_mode" {
  command = plan

  variables {
    contributor_insights = { mode = "ALL" }
  }

  expect_failures = [var.contributor_insights]
}

run "refuse_insights_index" {
  command = plan

  variables {
    contributor_insights = { enabled = true, indexes = ["other"] }
  }

  expect_failures = [var.contributor_insights]
}

run "refuse_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "refuse_alarm_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["latency"] }
  }

  expect_failures = [var.alarms]
}

run "refuse_alarm_not_here" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { kinesis_delay = 5 } }
  }

  expect_failures = [var.alarms]
}

run "refuse_alarm_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { read_throttles = 0 } }
  }

  expect_failures = [var.alarms]
}

run "refuse_alert_label" {
  command = plan

  variables {
    alerts = { "A b" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "refuse_alert_topic" {
  command = plan

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "refuse_alert_event" {
  command = plan

  variables {
    alerts = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["read"] } }
  }

  expect_failures = [var.alerts]
}

run "refuse_key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_signing" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuse_key_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "org_paths" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["*"] }], conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/*"] }] } }
  }

  assert {
    condition     = length(aws_dynamodb_resource_policy.this) == 1
    error_message = "A part of the organization can get access."
  }
}

run "refuse_all_values" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["dynamodb:GetItem"], principals = [{ type = "AWS", identifiers = ["*"] }], conditions = [{ test = "ForAllValues:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "schema_first" {
  command   = apply
  state_key = "schema"

  variables {
    sort_key      = { name = "at", type = "N" }
    local_indexes = { by-total = { sort_key = { name = "total", type = "N" } } }
  }

  assert {
    condition     = aws_dynamodb_table.this.range_key == "at"
    error_message = "A table to change."
  }
}

run "refuse_later_name" {
  command   = plan
  state_key = "schema"

  variables {
    name          = "other"
    sort_key      = { name = "at", type = "N" }
    local_indexes = { by-total = { sort_key = { name = "total", type = "N" } } }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_later_partition_key" {
  command   = plan
  state_key = "schema"

  variables {
    partition_key = { name = "order_id" }
    sort_key      = { name = "at", type = "N" }
    local_indexes = { by-total = { sort_key = { name = "total", type = "N" } } }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_later_sort_key" {
  command   = plan
  state_key = "schema"

  variables {
    sort_key      = { name = "ordered_at", type = "N" }
    local_indexes = { by-total = { sort_key = { name = "total", type = "N" } } }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_later_sort_key_gone" {
  command   = plan
  state_key = "schema"

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_later_local_index_gone" {
  command   = plan
  state_key = "schema"

  variables {
    sort_key = { name = "at", type = "N" }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_later_local_index_name" {
  command   = plan
  state_key = "schema"

  variables {
    sort_key      = { name = "at", type = "N" }
    local_indexes = { by-sum = { sort_key = { name = "total", type = "N" } } }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "refuse_later_local_index_attributes" {
  command   = plan
  state_key = "schema"

  variables {
    sort_key      = { name = "at", type = "N" }
    local_indexes = { by-total = { sort_key = { name = "total", type = "N" }, attributes = ["a"] } }
  }

  expect_failures = [aws_dynamodb_table.this]
}

run "name_kept" {
  command   = apply
  state_key = "schema"

  variables {
    name          = "other"
    table_name    = "shop-dev-orders"
    sort_key      = { name = "at", type = "N" }
    local_indexes = { by-total = { sort_key = { name = "total", type = "N" } } }
  }

  assert {
    condition     = aws_dynamodb_table.this.name == "shop-dev-orders" && output.arn == run.schema_first.arn
    error_message = "table_name keeps the table when the other names change."
  }
}

run "insights_mode_changed" {
  command   = apply
  state_key = "insights"

  variables {
    contributor_insights = { enabled = true }
  }

  assert {
    condition     = aws_dynamodb_contributor_insights.this["table"].mode == "THROTTLED_KEYS" && terraform_data.insights_mode.output == "THROTTLED_KEYS"
    error_message = "A new mode turns the insights off and on again."
  }
}

run "wrong_schedule_label" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { "Day 1" = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5 } } } }
  }

  expect_failures = [var.capacity]
}

run "wrong_schedule_expression" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { day = { expression = "0 7 * * *", min = 1, max = 5 } } } }
  }

  expect_failures = [var.capacity]
}

run "wrong_schedule_limits" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 5, max = 1 } } } }
  }

  expect_failures = [var.capacity]
}

run "wrong_schedule_low" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 0, max = 5 } } } }
  }

  expect_failures = [var.capacity]
}

run "alert_with_one_event" {
  command = plan

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["deleted"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).detail["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).detail.eventName[0] == "DeleteTable" && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).detail.eventSource[0] == "dynamodb.amazonaws.com"
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}

run "items" {
  command   = apply
  state_key = "items"

  variables {
    sort_key = { name = "position", type = "N" }
    items = {
      first  = jsonencode({ customer_id = "a \"b\" <c>", position = 1, rate = 1.5, active = true, looks_like_bool = "true", looks_like_number = "7", nothing = null, tags = ["x", 2, false], owner = { team = "shop", size = 3 }, none = [], empty = {} })
      second = jsonencode({ customer_id = "a", position = 2 })
    }
  }

  assert {
    condition = jsondecode(aws_dynamodb_table_item.this["first"].item) == {
      customer_id = { S = "a \"b\" <c>" }, position = { N = "1" }, rate = { N = "1.5" }, active = { BOOL = true }, looks_like_bool = { S = "true" }, looks_like_number = { S = "7" }, nothing = { NULL = true }
      tags        = { L = [{ S = "x" }, { N = "2" }, { BOOL = false }] }, owner = { M = { team = { S = "shop" }, size = { N = "3" } } }, none = { L = [] }, empty = { M = {} }
    }
    error_message = "Each value must get its type in DynamoDB."
  }

  assert {
    condition     = length(aws_dynamodb_table_item.this) == 2 && aws_dynamodb_table_item.this["second"].hash_key == "customer_id" && aws_dynamodb_table_item.this["second"].range_key == "position" && aws_dynamodb_table_item.this["second"].table_name == "shop-dev-orders"
    error_message = "The item must go into this table, with its keys."
  }
}

run "refuses_item_without_json" {
  command = plan

  variables {
    items = { a = "x" }
  }

  expect_failures = [var.items]
}

run "refuses_item_without_key" {
  command = plan

  variables {
    items = { a = jsonencode({ x = "a" }) }
  }

  expect_failures = [var.items]
}

run "refuses_item_with_other_key_type" {
  command = plan

  variables {
    items = { a = jsonencode({ customer_id = 1 }) }
  }

  expect_failures = [var.items]
}

run "refuses_item_with_empty_key" {
  command = plan

  variables {
    items = { a = jsonencode({ customer_id = "" }) }
  }

  expect_failures = [var.items]
}

run "refuses_items_with_binary_key" {
  command = plan

  variables {
    partition_key = { name = "customer_id", type = "B" }
    items         = { a = jsonencode({ customer_id = "a" }) }
  }

  expect_failures = [var.items]
}

run "refuses_items_with_the_same_key" {
  command = plan

  variables {
    items = { a = jsonencode({ customer_id = "a", x = 1 }), b = jsonencode({ customer_id = "a", x = 2 }) }
  }

  expect_failures = [var.items]
}

run "refuses_deep_items" {
  command = plan

  variables {
    items = { a = jsonencode({ customer_id = "a", x = { y = { z = 1 } } }) }
  }

  expect_failures = [var.items]
}

run "refuses_huge_items" {
  command = plan

  variables {
    items = { a = jsonencode({ customer_id = "a", x = join("", [for i in range(1000) : format("%0400d", i)]) }) }
  }

  expect_failures = [var.items]
}

run "scaling_waits_and_seasons" {
  command   = apply
  state_key = "scaling_waits"

  variables {
    capacity = {
      mode  = "provisioned"
      read  = { min = 5, max = 100, wait_after_adding_seconds = 60, wait_after_removing_seconds = 900, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 50, max = 400, start_time = "2026-11-20T00:00:00Z", end_time = "2026-12-01T00:00:00Z" } } }
      write = { min = 2, max = 50, wait_after_removing_seconds = 0 }
    }
  }

  assert {
    condition     = { for key, policy in aws_appautoscaling_policy.this : key => jsonencode([policy.target_tracking_scaling_policy_configuration[0].scale_out_cooldown, policy.target_tracking_scaling_policy_configuration[0].scale_in_cooldown]) } == { read = "[60,900]", write = "[null,0]" }
    error_message = "The pauses must reach the policies."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["read/sale"].start_time == "2026-11-20T00:00:00Z" && aws_appautoscaling_scheduled_action.this["read/sale"].end_time == "2026-12-01T00:00:00Z"
    error_message = "The season must reach the schedule."
  }
}

run "scaling_without_waits_and_seasons" {
  command   = apply
  state_key = "scaling_waits"

  variables {
    capacity = {
      mode  = "provisioned"
      read  = { min = 5, max = 100, schedules = { sale = { expression = "cron(0 7 * * ? *)", min = 50, max = 400 } } }
      write = { min = 2, max = 50 }
    }
  }

  assert {
    condition     = alltrue([for policy in aws_appautoscaling_policy.this : policy.target_tracking_scaling_policy_configuration[0].scale_out_cooldown == null && policy.target_tracking_scaling_policy_configuration[0].scale_in_cooldown == null]) && aws_appautoscaling_scheduled_action.this["read/sale"].start_time == null && aws_appautoscaling_scheduled_action.this["read/sale"].end_time == null
    error_message = "Without the fields nothing is sent."
  }
}

run "refuse_capacity_wait" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, wait_after_adding_seconds = 3601 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_capacity_wait_part" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, wait_after_removing_seconds = 1.5 } }
  }

  expect_failures = [var.capacity]
}

run "refuse_schedule_start_time" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5, start_time = "tomorrow" } } } }
  }

  expect_failures = [var.capacity]
}

run "refuse_schedule_end_before_start" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read = { min = 1, max = 2 }, write = { min = 1, max = 2, schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", min = 1, max = 5, start_time = "2026-12-01T00:00:00Z", end_time = "2026-11-01T00:00:00Z" } } } }
  }

  expect_failures = [var.capacity]
}

run "statement_for_zero_etl_covers_exports" {
  command   = apply
  state_key = "exports"

  variables {
    policy_statements = {
      Glue = {
        actions    = ["dynamodb:DescribeExport", "dynamodb:DescribeTable", "dynamodb:ExportTableToPointInTime"]
        principals = [{ type = "Service", identifiers = ["glue.amazonaws.com"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }

      Look = {
        actions    = ["dynamodb:DescribeTable"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/reports"] }]
      }
    }
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(aws_dynamodb_resource_policy.this["table"].policy).Statement : statement.Resource]) == jsonencode([["*"], ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"]])
    error_message = "Only the statement with DescribeExport must also cover the exports of the table."
  }
}
