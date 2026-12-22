# A missing or null kms_key_arn is a hard Terraform error (required, nullable = false) raised before
# any validation runs, so expect_failures cannot catch it and no run tests it.

mock_provider "aws" {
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

  mock_resource "aws_dynamodb_table" {
    defaults = {
      id         = "core-prod-orders"
      arn        = "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders"
      stream_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/stream/2026-12-17T00:00:00.000"
    }
  }

  mock_resource "aws_dynamodb_resource_policy" {
    defaults = {
      id          = "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders"
      revision_id = "1"
    }
  }

  mock_resource "aws_dynamodb_kinesis_streaming_destination" {
    defaults = {
      id = "core-prod-orders,arn:aws:kinesis:us-east-1:111122223333:stream/orders-changes"
    }
  }

  mock_resource "aws_dynamodb_contributor_insights" {
    defaults = {
      id = "core-prod-orders"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:core-prod-orders-mock"
    }
  }
}

variables {
  application = "core"
  environment = "prod"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  key = {
    hash = { name = "pk", type = "S" }
  }
}

# ---------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_dynamodb_table.this.name == "core-prod-orders" && aws_dynamodb_table.this.billing_mode == "PAY_PER_REQUEST"
    error_message = "The table is <application>-<environment>-<name> in on-demand (PAY_PER_REQUEST) mode."
  }

  assert {
    condition     = length(aws_dynamodb_table.this.on_demand_throughput) == 0 && length(aws_dynamodb_table.this.warm_throughput) == 0 && !local.provisioned
    error_message = "On-demand by default with no on_demand_throughput and no warm_throughput block; no capacity units are sent."
  }

  assert {
    condition     = aws_dynamodb_table.this.deletion_protection_enabled == true && aws_dynamodb_table.this.table_class == "STANDARD"
    error_message = "Deletion protection is on and the table class is STANDARD by default."
  }

  assert {
    condition     = aws_dynamodb_table.this.point_in_time_recovery[0].enabled == true && aws_dynamodb_table.this.point_in_time_recovery[0].recovery_period_in_days == 35
    error_message = "PITR is always on with a 35-day window by default."
  }

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].enabled == true && aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == var.kms_key_arn
    error_message = "Server-side encryption is on with the caller's key (never the AWS owned or AWS managed key)."
  }

  assert {
    condition     = aws_dynamodb_table.this.stream_enabled == false && output.stream_arn == null
    error_message = "The stream is off by default and stream_arn is null."
  }

  assert {
    condition     = aws_dynamodb_table.this.ttl[0].enabled == false
    error_message = "TTL is off by default."
  }

  assert {
    condition     = aws_dynamodb_table.this.hash_key == "pk" && aws_dynamodb_table.this.range_key == null && length(aws_dynamodb_table.this.global_secondary_index) == 0 && length(aws_dynamodb_table.this.local_secondary_index) == 0
    error_message = "The hash key is pk, with no range key and no indexes."
  }

  assert {
    condition     = length(aws_dynamodb_table.this.attribute) == 1 && one(aws_dynamodb_table.this.attribute).name == "pk" && one(aws_dynamodb_table.this.attribute).type == "S"
    error_message = "The only attribute definition is the hash key."
  }

  assert {
    condition = aws_dynamodb_table.this.tags == tomap({
      Application = "core"
      Environment = "prod"
      Name        = "core-prod-orders"
      ManagedBy   = "Terraform"
    })
    error_message = "The table carries exactly the four governance tags."
  }

  assert {
    condition     = length(aws_dynamodb_resource_policy.this) == 0 && length(aws_dynamodb_kinesis_streaming_destination.this) == 0 && length(aws_dynamodb_contributor_insights.this) == 0 && length(module.alarms) == 0
    error_message = "No resource policy, Kinesis destination, Contributor Insights or alarms by default."
  }

  assert {
    condition     = output.id == "core-prod-orders" && output.name == "core-prod-orders" && output.arn == "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders"
    error_message = "id and name are the table name; arn is the table ARN."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn && output.index_arns == {} && output.alarm_arns == {}
    error_message = "kms_key_arn reads back the key; index_arns and alarm_arns are empty."
  }

  assert {
    condition     = length(aws_dynamodb_table.this.replica) == 0 && length(data.aws_kms_key.replica) == 0 && output.replica_arns == {} && output.replica_stream_arns == {}
    error_message = "No replicas by default: no replica block, no replica key check, and empty replica_arns and replica_stream_arns."
  }
}

run "attributes_derived" {
  command = plan

  variables {
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    global_secondary_indexes = {
      by_status = {
        hash_keys  = [{ name = "status", type = "S" }]
        range_keys = [{ name = "created_at", type = "N" }]
      }
      by_tenant_region = {
        hash_keys       = [{ name = "tenant", type = "S" }, { name = "region", type = "S" }]
        range_keys      = [{ name = "sk", type = "S" }]
        projection_type = "KEYS_ONLY"
      }
    }
    local_secondary_indexes = {
      by_updated = {
        range_key          = { name = "updated_at", type = "N" }
        projection_type    = "INCLUDE"
        non_key_attributes = ["status"]
      }
    }
  }

  assert {
    condition = { for attr in aws_dynamodb_table.this.attribute : attr.name => attr.type } == {
      pk         = "S"
      sk         = "S"
      status     = "S"
      created_at = "N"
      tenant     = "S"
      region     = "S"
      updated_at = "N"
    }
    error_message = "The attribute set is exactly the key attributes of the table, the GSIs and the LSI."
  }

  assert {
    condition     = length(aws_dynamodb_table.this.attribute) == 7
    error_message = "A key shared by the table and a GSI (sk) is defined once."
  }

  assert {
    condition = one([
      for gsi in aws_dynamodb_table.this.global_secondary_index : [for schema in gsi.key_schema : "${schema.key_type}:${schema.attribute_name}"] if gsi.name == "by_tenant_region"
    ]) == ["HASH:tenant", "HASH:region", "RANGE:sk"]
    error_message = "A multi-attribute GSI key lists every HASH entry before the RANGE entries, in the caller's order."
  }

  assert {
    condition     = one([for lsi in aws_dynamodb_table.this.local_secondary_index : lsi if lsi.name == "by_updated"]).range_key == "updated_at" && one([for lsi in aws_dynamodb_table.this.local_secondary_index : lsi if lsi.name == "by_updated"]).non_key_attributes == tolist(["status"])
    error_message = "The LSI uses its range key and INCLUDE projection."
  }

  assert {
    condition = output.index_arns == {
      by_status        = "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/index/by_status"
      by_tenant_region = "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/index/by_tenant_region"
      by_updated       = "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/index/by_updated"
    }
    error_message = "index_arns maps every GSI and LSI name to <table arn>/index/<name>, known at plan."
  }
}

run "provisioned" {
  command = plan

  variables {
    capacity = { mode = "provisioned", read_units = 5, write_units = 10 }
    global_secondary_indexes = {
      by_status = {
        hash_keys   = [{ name = "status", type = "S" }]
        read_units  = 2
        write_units = 3
      }
    }
  }

  assert {
    condition     = aws_dynamodb_table.this.billing_mode == "PROVISIONED" && aws_dynamodb_table.this.read_capacity == 5 && aws_dynamodb_table.this.write_capacity == 10
    error_message = "Provisioned mode sends the table read and write units."
  }

  assert {
    condition     = one(aws_dynamodb_table.this.global_secondary_index).read_capacity == 2 && one(aws_dynamodb_table.this.global_secondary_index).write_capacity == 3
    error_message = "Each GSI states its own units; it does not inherit the table's."
  }

  assert {
    condition     = length(aws_dynamodb_table.this.on_demand_throughput) == 0 && length(one(aws_dynamodb_table.this.global_secondary_index).on_demand_throughput) == 0
    error_message = "No on_demand_throughput in provisioned mode."
  }
}

run "on_demand_max" {
  command = plan

  variables {
    capacity = { on_demand_max_read_units = 100, on_demand_max_write_units = -1 }
    global_secondary_indexes = {
      by_status = {
        hash_keys                = [{ name = "status", type = "S" }]
        on_demand_max_read_units = 50
      }
    }
  }

  assert {
    condition     = aws_dynamodb_table.this.on_demand_throughput[0].max_read_request_units == 100 && aws_dynamodb_table.this.on_demand_throughput[0].max_write_request_units == -1
    error_message = "The table on-demand maximums are sent; -1 (remove) is accepted."
  }

  assert {
    condition     = one(aws_dynamodb_table.this.global_secondary_index).on_demand_throughput[0].max_read_request_units == 50
    error_message = "The GSI on-demand maximum is sent."
  }
}

run "tags_governance" {
  command = plan

  variables {
    tags = {
      Name        = "caller"
      Application = "caller"
      Environment = "caller"
      ManagedBy   = "caller"
      Team        = "data"
    }
  }

  assert {
    condition = aws_dynamodb_table.this.tags == tomap({
      Application = "core"
      Environment = "prod"
      Name        = "core-prod-orders"
      ManagedBy   = "Terraform"
      Team        = "data"
    })
    error_message = "Governance tags win over caller tags; extra caller tags are kept."
  }
}

run "tags_46_pass" {
  command = plan

  variables {
    tags = { for index in range(42) : "tag${index}" => "value" }
  }

  assert {
    condition     = length(aws_dynamodb_table.this.tags) == 46
    error_message = "42 caller tags plus 4 governance tags (46 total) are accepted."
  }
}

run "policy_roles" {
  command = apply

  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }] }
    }
    local_secondary_indexes = {
      by_updated = { range_key = { name = "updated_at", type = "N" } }
    }
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    reader_role_arns = {
      reporting = "arn:aws:iam::111122223333:role/reporting"
      api       = "arn:aws:iam::111122223333:role/service/api"
    }
    writer_role_arns = {
      api = "arn:aws:iam::111122223333:role/service/api"
    }
  }

  assert {
    condition     = length(aws_dynamodb_resource_policy.this) == 1 && aws_dynamodb_resource_policy.this[0].resource_arn == output.arn
    error_message = "One resource policy on the table ARN."
  }

  assert {
    condition     = jsondecode(aws_dynamodb_resource_policy.this[0].policy).Version == "2012-10-17" && [for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement.Sid] == ["Readers", "Writers"]
    error_message = "Version 2012-10-17 with one Readers and one Writers statement."
  }

  assert {
    condition = one([for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement if statement.Sid == "Readers"]) == {
      Sid       = "Readers"
      Effect    = "Allow"
      Principal = { AWS = ["arn:aws:iam::111122223333:role/reporting", "arn:aws:iam::111122223333:role/service/api"] }
      Action    = ["dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
      Resource = [
        "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders",
        "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/index/by_status",
        "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/index/by_updated",
      ]
    }
    error_message = "Readers get the four read actions on the table and every explicit index ARN."
  }

  assert {
    condition = one([for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement if statement.Sid == "Writers"]) == {
      Sid       = "Writers"
      Effect    = "Allow"
      Principal = { AWS = ["arn:aws:iam::111122223333:role/service/api"] }
      Action    = ["dynamodb:BatchWriteItem", "dynamodb:DeleteItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
      Resource  = ["arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders"]
    }
    error_message = "Writers get the four write actions on the table ARN only."
  }

  assert {
    condition     = !strcontains(aws_dynamodb_resource_policy.this[0].policy, "\"*\"") && !strcontains(aws_dynamodb_resource_policy.this[0].policy, "dynamodb:*") && !strcontains(aws_dynamodb_resource_policy.this[0].policy, "index/*")
    error_message = "No * principal, no dynamodb:* action and no index wildcard."
  }

  assert {
    condition     = length(aws_dynamodb_resource_policy.this[0].policy) < 20000
    error_message = "The policy is under 20,000 characters."
  }
}

run "policy_readers_only" {
  command = plan

  variables {
    reader_role_arns = { reporting = "arn:aws:iam::111122223333:role/reporting" }
  }

  assert {
    condition     = [for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement.Sid] == ["Readers"]
    error_message = "With writer_role_arns empty only the Readers statement is written."
  }
}

run "policy_writers_only" {
  command = plan

  variables {
    writer_role_arns = { ingest = "arn:aws:iam::111122223333:role/ingest" }
  }

  assert {
    condition     = [for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement.Sid] == ["Writers"]
    error_message = "With reader_role_arns empty only the Writers statement is written."
  }
}

run "kinesis_on" {
  command = plan

  variables {
    kinesis = { enabled = true, stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-changes" }
  }

  assert {
    condition     = length(aws_dynamodb_kinesis_streaming_destination.this) == 1 && aws_dynamodb_kinesis_streaming_destination.this[0].stream_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/orders-changes" && aws_dynamodb_kinesis_streaming_destination.this[0].table_name == "core-prod-orders"
    error_message = "One streaming destination to the caller's stream for this table; the module creates no stream."
  }
}

run "stream_on" {
  command = apply

  variables {
    stream = { enabled = true }
  }

  assert {
    condition     = aws_dynamodb_table.this.stream_enabled == true && aws_dynamodb_table.this.stream_view_type == "NEW_AND_OLD_IMAGES"
    error_message = "The stream is on with the default view type NEW_AND_OLD_IMAGES."
  }

  assert {
    condition     = output.stream_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/core-prod-orders/stream/2026-12-17T00:00:00.000"
    error_message = "stream_arn is the table's latest stream ARN."
  }
}

run "stream_keys_only" {
  command = plan

  variables {
    stream = { enabled = true, view_type = "KEYS_ONLY" }
  }

  assert {
    condition     = aws_dynamodb_table.this.stream_view_type == "KEYS_ONLY"
    error_message = "The view type is sent when the stream is on."
  }
}

run "replicas_on" {
  command   = apply
  state_key = "replicas"

  variables {
    stream = { enabled = true }
    replicas = {
      "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/mrk-0d4b3c7e8f1a4b2c9d3e5f6a7b8c9d0e" }
      "eu-west-1" = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f", deletion_protection = false, point_in_time_recovery = false }
    }
  }

  override_data {
    target = data.aws_kms_key.replica["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/mrk-0d4b3c7e8f1a4b2c9d3e5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  override_data {
    target = data.aws_kms_key.replica["eu-west-1"]
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = length(aws_dynamodb_table.this.replica) == 2 && toset([for r in aws_dynamodb_table.this.replica : r.region_name]) == toset(["us-west-2", "eu-west-1"])
    error_message = "One replica block per replicas key, named by its Region."
  }

  assert {
    condition     = alltrue([for r in aws_dynamodb_table.this.replica : r.kms_key_arn == var.replicas[r.region_name].kms_key_arn && data.aws_kms_key.replica[r.region_name].region == r.region_name])
    error_message = "Each replica is encrypted with its own checked key, read in the replica's Region."
  }

  assert {
    condition     = one([for r in aws_dynamodb_table.this.replica : r if r.region_name == "us-west-2"]).deletion_protection_enabled == true && one([for r in aws_dynamodb_table.this.replica : r if r.region_name == "us-west-2"]).point_in_time_recovery == true
    error_message = "Replica deletion protection and PITR are on by default."
  }

  assert {
    condition     = one([for r in aws_dynamodb_table.this.replica : r if r.region_name == "eu-west-1"]).deletion_protection_enabled == false && one([for r in aws_dynamodb_table.this.replica : r if r.region_name == "eu-west-1"]).point_in_time_recovery == false
    error_message = "deletion_protection and point_in_time_recovery are set per replica."
  }

  assert {
    condition     = alltrue([for r in aws_dynamodb_table.this.replica : r.propagate_tags == true && r.consistency_mode == "EVENTUAL"])
    error_message = "Every replica takes the table's tags (governance tags included) and uses multi-Region eventual consistency."
  }

  assert {
    condition     = aws_dynamodb_table.this.server_side_encryption[0].kms_key_arn == var.kms_key_arn && aws_dynamodb_table.this.point_in_time_recovery[0].enabled == true
    error_message = "The table itself keeps its key and PITR."
  }

  assert {
    condition = output.replica_arns == {
      "us-west-2" = "arn:aws:dynamodb:us-west-2:111122223333:table/core-prod-orders"
      "eu-west-1" = "arn:aws:dynamodb:eu-west-1:111122223333:table/core-prod-orders"
    }
    error_message = "replica_arns maps each Region to the table ARN in that Region."
  }

  assert {
    condition     = toset(keys(output.replica_stream_arns)) == toset(["us-west-2", "eu-west-1"])
    error_message = "replica_stream_arns has one entry per replica Region."
  }
}

run "replicas_one_region" {
  command = plan

  variables {
    stream   = { enabled = true, view_type = "NEW_AND_OLD_IMAGES" }
    replicas = { "ap-southeast-2" = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }

  assert {
    condition     = length(aws_dynamodb_table.this.replica) == 1 && one(aws_dynamodb_table.this.replica).region_name == "ap-southeast-2" && output.replica_arns == { "ap-southeast-2" = "arn:aws:dynamodb:ap-southeast-2:111122223333:table/core-prod-orders" }
    error_message = "A single replica plans with its Region and a plan-time ARN."
  }
}

run "ttl_on" {
  command = plan

  variables {
    ttl = { attribute_name = "expires_at" }
  }

  assert {
    condition     = aws_dynamodb_table.this.ttl[0].enabled == true && aws_dynamodb_table.this.ttl[0].attribute_name == "expires_at"
    error_message = "TTL is on for the named attribute."
  }
}

run "ttl_disable" {
  command = plan

  variables {
    ttl = { attribute_name = "expires_at", enabled = false }
  }

  assert {
    condition     = aws_dynamodb_table.this.ttl[0].enabled == false && aws_dynamodb_table.this.ttl[0].attribute_name == "expires_at"
    error_message = "TTL is turned off with the attribute name AWS needs to disable it."
  }
}

run "pitr_days" {
  command = plan

  variables {
    table = { pitr_recovery_days = 7 }
  }

  assert {
    condition     = aws_dynamodb_table.this.point_in_time_recovery[0].enabled == true && aws_dynamodb_table.this.point_in_time_recovery[0].recovery_period_in_days == 7
    error_message = "PITR stays on with the caller's window."
  }
}

run "table_class_ia" {
  command = plan

  variables {
    table = { table_class = "STANDARD_INFREQUENT_ACCESS", deletion_protection = false }
  }

  assert {
    condition     = aws_dynamodb_table.this.table_class == "STANDARD_INFREQUENT_ACCESS" && aws_dynamodb_table.this.deletion_protection_enabled == false
    error_message = "The table class and the deletion protection switch are passed through."
  }
}

run "warm_throughput" {
  command = plan

  variables {
    capacity = { warm_read_units = 12000, warm_write_units = 4000 }
  }

  assert {
    condition     = aws_dynamodb_table.this.warm_throughput[0].read_units_per_second == 12000 && aws_dynamodb_table.this.warm_throughput[0].write_units_per_second == 4000
    error_message = "Warm throughput is sent when set."
  }
}

run "insights_on" {
  command = plan

  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }] }
      by_tenant = { hash_keys = [{ name = "tenant", type = "S" }] }
    }
    contributor_insights = { enabled = true, mode = "ACCESSED_AND_THROTTLED_KEYS", gsi_names = ["by_status"] }
  }

  assert {
    condition     = keys(aws_dynamodb_contributor_insights.this) == ["by_status", "table"]
    error_message = "Insights for the table (key table) and each listed GSI (key = index name)."
  }

  assert {
    condition     = aws_dynamodb_contributor_insights.this["table"].index_name == null && aws_dynamodb_contributor_insights.this["by_status"].index_name == "by_status"
    error_message = "The table entry has no index name; the GSI entry names its index."
  }

  assert {
    condition     = alltrue([for insight in aws_dynamodb_contributor_insights.this : insight.mode == "ACCESSED_AND_THROTTLED_KEYS" && insight.table_name == "core-prod-orders"])
    error_message = "Every insights resource uses the caller's mode on this table."
  }
}

run "insights_off_ignores_gsi_names" {
  command = plan

  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }] }
    }
    contributor_insights = { gsi_names = ["by_status"] }
  }

  assert {
    condition     = length(aws_dynamodb_contributor_insights.this) == 0
    error_message = "gsi_names with enabled = false is a no-op."
  }
}

run "alarms_provisioned" {
  command = apply

  variables {
    capacity = { mode = "provisioned", read_units = 5, write_units = 5 }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
  }

  assert {
    condition = sort(keys(output.alarm_arns)) == tolist([
      "read_capacity_utilization",
      "read_key_range_throttle",
      "read_provisioned_throttle",
      "write_capacity_utilization",
      "write_key_range_throttle",
      "write_provisioned_throttle",
    ])
    error_message = "Provisioned mode has the provisioned throttle pair, the utilization pair and the key-range pair."
  }

  assert {
    condition     = alltrue([for key, name in module.alarms[0].alarm_names : name == "core-prod-orders-${key}"])
    error_message = "Alarm names are <rendered_name>-<key>."
  }

  assert {
    condition     = local.alarms["read_provisioned_throttle"].metric_name == "ReadProvisionedThroughputThrottleEvents" && local.alarms["read_provisioned_throttle"].namespace == "AWS/DynamoDB" && local.alarms["read_provisioned_throttle"].dimensions == { TableName = "core-prod-orders" } && local.alarms["read_provisioned_throttle"].statistic == "Sum" && local.alarms["read_provisioned_throttle"].threshold == 1
    error_message = "Throttle alarms sum the AWS/DynamoDB metric on TableName with threshold 1."
  }

  assert {
    condition     = local.alarms["read_provisioned_throttle"].period == 300 && local.alarms["read_provisioned_throttle"].evaluation_periods == 3 && local.alarms["read_provisioned_throttle"].datapoints_to_alarm == 3 && local.alarms["read_provisioned_throttle"].treat_missing_data == "notBreaching" && local.alarms["read_provisioned_throttle"].comparison_operator == "GreaterThanOrEqualToThreshold"
    error_message = "Alarms use 300 s periods, 3 of 3 datapoints, >= threshold and notBreaching."
  }

  assert {
    condition     = local.alarms["write_capacity_utilization"].metric_queries.e1.expression == "m1 / (m2 * 300) * 100" && local.alarms["write_capacity_utilization"].metric_queries.e1.return_data == true && local.alarms["write_capacity_utilization"].metric_queries.m1.metric_name == "ConsumedWriteCapacityUnits" && local.alarms["write_capacity_utilization"].metric_queries.m2.metric_name == "ProvisionedWriteCapacityUnits" && local.alarms["write_capacity_utilization"].threshold == 80
    error_message = "Utilization is metric math consumed / (provisioned * 300) * 100 with threshold 80."
  }
}

run "alarms_on_demand" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
  }

  assert {
    condition     = sort(keys(module.alarms[0].alarm_names)) == tolist(["read_key_range_throttle", "write_key_range_throttle"])
    error_message = "On-demand without a maximum has only the key-range pair."
  }
}

run "alarms_on_demand_max" {
  command = plan

  variables {
    capacity = { on_demand_max_read_units = 100, on_demand_max_write_units = 200 }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
  }

  assert {
    condition     = sort(keys(module.alarms[0].alarm_names)) == tolist(["read_key_range_throttle", "read_max_on_demand_throttle", "write_key_range_throttle", "write_max_on_demand_throttle"])
    error_message = "On-demand maximums add the max on-demand throttle pair."
  }
}

run "alarms_on_demand_max_removed" {
  command = plan

  variables {
    capacity = { on_demand_max_read_units = -1 }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
  }

  assert {
    condition     = sort(keys(module.alarms[0].alarm_names)) == tolist(["read_key_range_throttle", "write_key_range_throttle"])
    error_message = "-1 removes the maximum, so there is no max on-demand alarm."
  }
}

run "alarms_override_and_disable" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
      thresholds    = { read_key_range_throttle = 5 }
      disabled      = ["write_key_range_throttle"]
    }
  }

  assert {
    condition     = keys(local.alarms) == ["read_key_range_throttle"] && local.alarms["read_key_range_throttle"].threshold == 5
    error_message = "thresholds overrides by key and disabled skips a key."
  }
}

# ---------------------------------------------------------------------------------------------
# Negative runs: identity (V1 to V3)
# ---------------------------------------------------------------------------------------------

run "environment_qa_fails" {
  command = plan
  variables {
    environment = "qa"
  }
  expect_failures = [var.environment]
}

run "application_space_fails" {
  command = plan
  variables {
    application = "core app"
  }
  expect_failures = [var.application]
}

run "application_too_long_fails" {
  command = plan
  variables {
    application = join("", [for index in range(65) : "a"])
  }
  expect_failures = [var.application]
}

run "name_space_fails" {
  command = plan
  variables {
    name = "my orders"
  }
  expect_failures = [var.name]
}

run "name_too_long_fails" {
  command = plan
  variables {
    name = join("", [for index in range(65) : "n"])
  }
  expect_failures = [var.name]
}

run "tags_43_fails" {
  command = plan
  variables {
    tags = { for index in range(43) : "tag${index}" => "value" }
  }
  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: KMS (V4, inline key check, L6)
# ---------------------------------------------------------------------------------------------

run "kms_alias_fails" {
  command = plan
  variables {
    kms_key_arn = "alias/orders"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_fails" {
  command = plan
  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_empty_fails" {
  command = plan
  variables {
    kms_key_arn = ""
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_non_aws_partition_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:gcp:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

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

run "kms_rsa_fails" {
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

run "kms_sign_verify_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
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
  expect_failures = [data.aws_kms_key.this]
}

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

run "kms_other_region_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_other_partition_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws-cn:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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
# Negative runs: keys and indexes (V5, V9, V10, V11)
# ---------------------------------------------------------------------------------------------

run "key_type_x_fails" {
  command = plan
  variables {
    key = { hash = { name = "pk", type = "X" } }
  }
  expect_failures = [var.key]
}

run "key_empty_name_fails" {
  command = plan
  variables {
    key = { hash = { name = "", type = "S" } }
  }
  expect_failures = [var.key]
}

run "key_type_conflict_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_pk_number = { hash_keys = [{ name = "pk", type = "N" }] }
    }
  }
  expect_failures = [var.key]
}

run "gsi_zero_hash_keys_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_nothing = { hash_keys = [] }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_five_hash_keys_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_many = { hash_keys = [for index in range(5) : { name = "h${index}", type = "S" }] }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_five_range_keys_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_many = {
        hash_keys  = [{ name = "status", type = "S" }]
        range_keys = [for index in range(5) : { name = "r${index}", type = "S" }]
      }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_name_space_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      "by status" = { hash_keys = [{ name = "status", type = "S" }] }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_key_type_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "BOOL" }] }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_lsi_same_name_fails" {
  command = plan
  variables {
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }] }
    }
    local_secondary_indexes = {
      by_status = { range_key = { name = "status", type = "S" } }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_include_without_attributes_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }], projection_type = "INCLUDE" }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_all_with_attributes_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }], projection_type = "ALL", non_key_attributes = ["total"] }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_bad_projection_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }], projection_type = "SOME" }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "non_key_attributes_over_100_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = {
        hash_keys          = [{ name = "status", type = "S" }]
        projection_type    = "INCLUDE"
        non_key_attributes = [for index in range(60) : "a${index}"]
      }
      by_tenant = {
        hash_keys          = [{ name = "tenant", type = "S" }]
        projection_type    = "INCLUDE"
        non_key_attributes = [for index in range(41) : "a${index}"]
      }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "lsi_six_fails" {
  command = plan
  variables {
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    local_secondary_indexes = { for index in range(6) : "lsi${index}" => { range_key = { name = "r${index}", type = "S" } } }
  }
  expect_failures = [var.local_secondary_indexes]
}

run "lsi_without_sort_key_fails" {
  command = plan
  variables {
    local_secondary_indexes = {
      by_updated = { range_key = { name = "updated_at", type = "N" } }
    }
  }
  expect_failures = [var.key]
}

run "lsi_name_invalid_fails" {
  command = plan
  variables {
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    local_secondary_indexes = {
      ab = { range_key = { name = "updated_at", type = "N" } }
    }
  }
  expect_failures = [var.local_secondary_indexes]
}

run "lsi_key_type_fails" {
  command = plan
  variables {
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    local_secondary_indexes = {
      by_updated = { range_key = { name = "updated_at", type = "X" } }
    }
  }
  expect_failures = [var.local_secondary_indexes]
}

run "lsi_include_without_attributes_fails" {
  command = plan
  variables {
    key = {
      hash  = { name = "pk", type = "S" }
      range = { name = "sk", type = "S" }
    }
    local_secondary_indexes = {
      by_updated = { range_key = { name = "updated_at", type = "N" }, projection_type = "INCLUDE" }
    }
  }
  expect_failures = [var.local_secondary_indexes]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: capacity (V6 to V8)
# ---------------------------------------------------------------------------------------------

run "capacity_mode_invalid_fails" {
  command = plan
  variables {
    capacity = { mode = "PAY_PER_REQUEST" }
  }
  expect_failures = [var.capacity]
}

run "provisioned_without_units_fails" {
  command = plan
  variables {
    capacity = { mode = "provisioned" }
  }
  expect_failures = [var.capacity]
}

run "provisioned_read_zero_fails" {
  command = plan
  variables {
    capacity = { mode = "provisioned", read_units = 0, write_units = 5 }
  }
  expect_failures = [var.capacity]
}

run "on_demand_with_units_fails" {
  command = plan
  variables {
    capacity = { read_units = 5, write_units = 5 }
  }
  expect_failures = [var.capacity]
}

run "on_demand_max_in_provisioned_fails" {
  command = plan
  variables {
    capacity = { mode = "provisioned", read_units = 5, write_units = 5, on_demand_max_read_units = 10 }
  }
  expect_failures = [var.capacity]
}

run "on_demand_max_zero_fails" {
  command = plan
  variables {
    capacity = { on_demand_max_read_units = 0 }
  }
  expect_failures = [var.capacity]
}

run "warm_read_100_fails" {
  command = plan
  variables {
    capacity = { warm_read_units = 100 }
  }
  expect_failures = [var.capacity]
}

run "warm_write_100_fails" {
  command = plan
  variables {
    capacity = { warm_write_units = 100 }
  }
  expect_failures = [var.capacity]
}

run "gsi_provisioned_missing_units_fails" {
  command = plan
  variables {
    capacity = { mode = "provisioned", read_units = 5, write_units = 5 }
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }] }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_on_demand_with_units_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }], read_units = 2, write_units = 2 }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_on_demand_max_in_provisioned_fails" {
  command = plan
  variables {
    capacity = { mode = "provisioned", read_units = 5, write_units = 5 }
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }], read_units = 2, write_units = 2, on_demand_max_read_units = 10 }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

run "gsi_on_demand_max_zero_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      by_status = { hash_keys = [{ name = "status", type = "S" }], on_demand_max_write_units = 0 }
    }
  }
  expect_failures = [var.global_secondary_indexes]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: table, stream, TTL, insights (V12 to V15)
# ---------------------------------------------------------------------------------------------

run "table_class_x_fails" {
  command = plan
  variables {
    table = { table_class = "X" }
  }
  expect_failures = [var.table]
}

run "pitr_0_fails" {
  command = plan
  variables {
    table = { pitr_recovery_days = 0 }
  }
  expect_failures = [var.table]
}

run "pitr_36_fails" {
  command = plan
  variables {
    table = { pitr_recovery_days = 36 }
  }
  expect_failures = [var.table]
}

run "stream_view_type_bad_fails" {
  command = plan
  variables {
    stream = { enabled = true, view_type = "ALL" }
  }
  expect_failures = [var.stream]
}

run "ttl_empty_name_fails" {
  command = plan
  variables {
    ttl = { attribute_name = "" }
  }
  expect_failures = [var.ttl]
}

run "insights_bad_mode_fails" {
  command = plan
  variables {
    contributor_insights = { enabled = true, mode = "ALL_KEYS" }
  }
  expect_failures = [var.contributor_insights]
}

run "insights_unknown_gsi_fails" {
  command = plan
  variables {
    contributor_insights = { enabled = true, gsi_names = ["by_missing"] }
  }
  expect_failures = [var.contributor_insights]
}

run "insights_gsi_named_table_fails" {
  command = plan
  variables {
    global_secondary_indexes = {
      table = { hash_keys = [{ name = "status", type = "S" }] }
    }
    contributor_insights = { enabled = true, gsi_names = ["table"] }
  }
  expect_failures = [var.contributor_insights]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: role maps (V16, L1 to L3)
# ---------------------------------------------------------------------------------------------

run "reader_user_arn_fails" {
  command = plan
  variables {
    reader_role_arns = { analyst = "arn:aws:iam::111122223333:user/analyst" }
  }
  expect_failures = [var.reader_role_arns]
}

run "reader_root_fails" {
  command = plan
  variables {
    reader_role_arns = { account = "arn:aws:iam::111122223333:root" }
  }
  expect_failures = [var.reader_role_arns]
}

run "reader_wildcard_fails" {
  command = plan
  variables {
    reader_role_arns = { any = "arn:aws:iam::111122223333:role/*" }
  }
  expect_failures = [var.reader_role_arns]
}

run "reader_assumed_role_fails" {
  command = plan
  variables {
    reader_role_arns = { session = "arn:aws:sts::111122223333:assumed-role/reporting/session" }
  }
  expect_failures = [var.reader_role_arns]
}

run "reader_bad_label_fails" {
  command = plan
  variables {
    reader_role_arns = { "Reporting Team" = "arn:aws:iam::111122223333:role/reporting" }
  }
  expect_failures = [var.reader_role_arns]
}

run "reader_bad_partition_fails" {
  command = plan
  variables {
    reader_role_arns = { reporting = "arn:gcp:iam::111122223333:role/reporting" }
  }
  expect_failures = [var.reader_role_arns]
}

run "writer_user_arn_fails" {
  command = plan
  variables {
    writer_role_arns = { ingest = "arn:aws:iam::111122223333:user/ingest" }
  }
  expect_failures = [var.writer_role_arns]
}

run "writer_bad_label_fails" {
  command = plan
  variables {
    writer_role_arns = { "1ingest" = "arn:aws:iam::111122223333:role/ingest" }
  }
  expect_failures = [var.writer_role_arns]
}

run "role_other_account_fails" {
  command = plan
  variables {
    writer_role_arns = { partner = "arn:aws:iam::000000000000:role/partner" }
  }
  expect_failures = [aws_dynamodb_resource_policy.this]
}

run "role_other_partition_fails" {
  command = plan
  variables {
    reader_role_arns = { reporting = "arn:aws-cn:iam::111122223333:role/reporting" }
  }
  expect_failures = [aws_dynamodb_resource_policy.this]
}

run "policy_too_large_fails" {
  command = plan
  variables {
    reader_role_arns = {
      for index in range(150) : "reader${index}" => "arn:aws:iam::111122223333:role/${join("/", [for segment in range(10) : "path${segment}abcdefghij"])}/reader-${index}"
    }
  }
  expect_failures = [aws_dynamodb_resource_policy.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: Kinesis (V17, L4)
# ---------------------------------------------------------------------------------------------

run "kinesis_firehose_fails" {
  command = plan
  variables {
    kinesis = { enabled = true, stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders" }
  }
  expect_failures = [var.kinesis]
}

run "kinesis_bad_arn_fails" {
  command = plan
  variables {
    kinesis = { enabled = true, stream_arn = "orders-changes" }
  }
  expect_failures = [var.kinesis]
}

run "kinesis_enabled_without_arn_fails" {
  command = plan
  variables {
    kinesis = { enabled = true }
  }
  expect_failures = [var.kinesis]
}

run "kinesis_arn_without_enabled_fails" {
  command = plan
  variables {
    kinesis = { stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders-changes" }
  }
  expect_failures = [var.kinesis]
}

run "kinesis_other_account_fails" {
  command = plan
  variables {
    kinesis = { enabled = true, stream_arn = "arn:aws:kinesis:us-east-1:000000000000:stream/orders-changes" }
  }
  expect_failures = [aws_dynamodb_kinesis_streaming_destination.this]
}

run "kinesis_other_region_fails" {
  command = plan
  variables {
    kinesis = { enabled = true, stream_arn = "arn:aws:kinesis:us-west-2:111122223333:stream/orders-changes" }
  }
  expect_failures = [aws_dynamodb_kinesis_streaming_destination.this]
}

# The aws-cn ARN passes the stream ARN pattern and fails the L4 partition part.
run "kinesis_other_partition_fails" {
  command = plan
  variables {
    kinesis = { enabled = true, stream_arn = "arn:aws-cn:kinesis:us-east-1:111122223333:stream/orders-changes" }
  }
  expect_failures = [aws_dynamodb_kinesis_streaming_destination.this]
}

# ---------------------------------------------------------------------------------------------
# Negative run: table ARN postcondition
# ---------------------------------------------------------------------------------------------

# The policy and index_arns use the naming-formula ARN; the postcondition fails at apply if AWS returns
# another. Its own state_key gives a fresh state, so the table is created (not reused from earlier
# apply runs) with the overridden ARN.
run "table_arn_mismatch_fails" {
  command   = apply
  state_key = "table_arn_mismatch"
  override_resource {
    target = aws_dynamodb_table.this
    values = {
      id  = "core-prod-orders"
      arn = "arn:aws:dynamodb:us-east-1:111122223333:table/other-table"
    }
  }
  expect_failures = [aws_dynamodb_table.this]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: replicas (V19 to V25, L7, L8, replica key check)
# ---------------------------------------------------------------------------------------------

run "replicas_region_invalid_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "uswest2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_region_uppercase_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "US-WEST-2" = { kms_key_arn = "arn:aws:kms:US-WEST-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [var.replicas]
}

# Map keys cannot repeat, so the duplicate differs in case; the Region format rule (V19) fails too.
run "replicas_region_duplicate_fails" {
  command = plan
  variables {
    stream = { enabled = true }
    replicas = {
      "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
      "US-West-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }
    }
  }
  expect_failures = [var.replicas]
}

run "replicas_without_stream_fails" {
  command = plan
  variables {
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_stream_keys_only_fails" {
  command = plan
  variables {
    stream   = { enabled = true, view_type = "KEYS_ONLY" }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_provisioned_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    capacity = { mode = "provisioned", read_units = 5, write_units = 5 }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_kms_null_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = null } }
  }
  expect_failures = [var.replicas]
}

run "replicas_kms_alias_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "alias/aws/dynamodb" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_kms_key_id_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_kms_other_region_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }
  expect_failures = [var.replicas]
}

run "replicas_own_region_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-east-1" = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }
  expect_failures = [data.aws_kms_key.replica]
}

# The aws-cn ARN passes the key ARN pattern and the Region match and fails the L8 partition check.
run "replicas_kms_other_partition_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws-cn:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  expect_failures = [data.aws_kms_key.replica]
}

run "replicas_kms_disabled_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  override_data {
    target = data.aws_kms_key.replica["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.replica]
}

run "replicas_kms_aws_managed_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  override_data {
    target = data.aws_kms_key.replica["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.replica]
}

run "replicas_kms_rsa_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  override_data {
    target = data.aws_kms_key.replica["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.replica]
}

run "replicas_kms_sign_verify_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  override_data {
    target = data.aws_kms_key.replica["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.replica]
}

run "replicas_kms_other_account_fails" {
  command = plan
  variables {
    stream   = { enabled = true }
    replicas = { "us-west-2" = { kms_key_arn = "arn:aws:kms:us-west-2:000000000000:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
  }
  override_data {
    target = data.aws_kms_key.replica["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:000000000000:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }
  expect_failures = [data.aws_kms_key.replica]
}

# ---------------------------------------------------------------------------------------------
# Negative runs: alarms (V18)
# ---------------------------------------------------------------------------------------------

run "alarms_unknown_threshold_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { system_errors = 1 } }
  }
  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", disabled = ["throttled_requests"] }
  }
  expect_failures = [var.alarms]
}

run "alarms_provisioned_key_on_demand_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { read_provisioned_throttle = 5 } }
  }
  expect_failures = [var.alarms]
}

run "alarms_max_key_without_max_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", disabled = ["write_max_on_demand_throttle"] }
  }
  expect_failures = [var.alarms]
}

run "alarms_sns_invalid_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops" }
  }
  expect_failures = [var.alarms]
}

run "alarms_without_sns_warns" {
  command = plan
  variables {
    alarms = { create = true }
  }
  expect_failures = [check.alarm_notifications]
}
