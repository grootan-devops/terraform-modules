variables {
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  node_type          = "dax.r7i.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  tables             = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders" } }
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

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_dax_cluster" {
    defaults = {
      id              = "shop-prod-orders"
      arn             = "arn:aws:dax:us-east-1:111122223333:cache/shop-prod-orders"
      cluster_address = "shop-prod-orders.l6fzcv.dax-clusters.us-east-1.amazonaws.com"
      port            = 9111
    }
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
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_dax_cluster.this.cluster_name == "shop-prod-orders" && aws_dax_cluster.this.node_type == "dax.r7i.large" && aws_dax_cluster.this.replication_factor == 1 && aws_dax_cluster.this.security_group_ids == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "One node with the base name, your node type and your security group."
  }

  assert {
    condition     = aws_dax_cluster.this.cluster_endpoint_encryption_type == "TLS" && aws_dax_cluster.this.server_side_encryption[0].enabled
    error_message = "Both kinds of encryption must be on."
  }

  assert {
    condition     = aws_dax_cluster.this.description == null
    error_message = "No description and no messages by default."
  }

  assert {
    condition     = aws_dax_subnet_group.this.name == "shop-prod-orders" && length(aws_dax_subnet_group.this.subnet_ids) == 3 && aws_dax_cluster.this.subnet_group_name == "shop-prod-orders"
    error_message = "The cluster must use its own subnet group with all subnets."
  }

  assert {
    condition     = { for parameter in aws_dax_parameter_group.this.parameters : parameter.name => parameter.value } == { query-ttl-millis = "300000", record-ttl-millis = "300000" } && aws_dax_cluster.this.parameter_group_name == "shop-prod-orders"
    error_message = "Both caches keep data for 5 minutes, like the AWS default."
  }

  assert {
    condition     = aws_dax_cluster.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" })
    error_message = "The cluster must have the governance tags."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-orders-dax-tables-us-east-1" && aws_dax_cluster.this.iam_role_arn == "arn:aws:iam::111122223333:role/mocked" && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The cluster must use the role of the module."
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([{
      Sid      = "ReadTables"
      Effect   = "Allow"
      Action   = ["dynamodb:BatchGetItem", "dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
      Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders"]
    }])
    error_message = "By default the role reads this table and nothing else."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:dax:us-east-1:111122223333:cache/shop-prod-orders" && output.port == 9111 && output.endpoint == "daxs://shop-prod-orders.l6fzcv.dax-clusters.us-east-1.amazonaws.com" && length(output.alarm_arns) == 0
    error_message = "The outputs must name the cluster and its TLS address, and there is no alarm."
  }

  assert {
    condition = jsondecode(output.reader_policy_json) == {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ReadThroughDax"
        Effect   = "Allow"
        Action   = ["dax:BatchGetItem", "dax:GetItem", "dax:Query", "dax:Scan"]
        Resource = "arn:aws:dax:us-east-1:111122223333:cache/shop-prod-orders"
      }]
    }
    error_message = "The reader policy must read through this cluster only."
  }

  assert {
    condition = jsondecode(output.writer_policy_json) == {
      Version = "2012-10-17"
      Statement = [{
        Sid      = "WriteThroughDax"
        Effect   = "Allow"
        Action   = ["dax:BatchWriteItem", "dax:ConditionCheckItem", "dax:DeleteItem", "dax:PutItem", "dax:UpdateItem"]
        Resource = "arn:aws:dax:us-east-1:111122223333:cache/shop-prod-orders"
      }]
    }
    error_message = "The writer policy must write through this cluster only."
  }
}

run "nulls" {
  command = apply

  variables {
    cluster_name             = null
    tags                     = null
    description              = null
    node_count               = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    item_ttl_seconds         = null
    query_ttl_seconds        = null
    maintenance_window       = null
    alarms                   = null
  }

  assert {
    condition     = aws_dax_cluster.this.cluster_name == "shop-prod-orders" && aws_dax_cluster.this.replication_factor == 1 && length(module.role) == 1 && length(output.alarm_arns) == 0 && alltrue([for parameter in aws_dax_parameter_group.this.parameters : parameter.value == "300000"])
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", access = null, indexes = null, kms_key_arn = null } }
    alarms = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = length(local.role_statements) == 1 && local.role_statements[0].Sid == "ReadTables" && length(output.alarm_arns) == 0
    error_message = "null fields must use the defaults."
  }
}

run "tables" {
  command = apply

  variables {
    tables = {
      orders    = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", access = "read_write", indexes = ["by-status", "by-customer"], kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
      customers = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-customers", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
      products  = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-products", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111" }
    }
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([
      {
        Sid      = "ReadTables"
        Effect   = "Allow"
        Action   = ["dynamodb:BatchGetItem", "dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
        Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-customers", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-products"]
      },
      {
        Sid    = "ReadAndWriteTables"
        Effect = "Allow"
        Action = [
          "dynamodb:BatchGetItem", "dynamodb:BatchWriteItem", "dynamodb:ConditionCheckItem", "dynamodb:DeleteItem", "dynamodb:DescribeTable",
          "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:Query", "dynamodb:Scan", "dynamodb:UpdateItem",
        ]
        Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders"]
      },
      {
        Sid      = "QueryIndexes"
        Effect   = "Allow"
        Action   = ["dynamodb:Query", "dynamodb:Scan"]
        Resource = ["arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/index/by-customer", "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/index/by-status"]
      },
      {
        Sid       = "DecryptTables"
        Effect    = "Allow"
        Action    = ["kms:Decrypt"]
        Resource  = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"]
        Condition = { StringEquals = { "kms:ViaService" = "dynamodb.us-east-1.amazonaws.com" } }
      },
    ])
    error_message = "Each table must get only its rights, each index and key by name, and the keys only through DynamoDB."
  }
}

run "names" {
  command = apply

  variables {
    name         = "orders-and-customers"
    cluster_name = "a2345678901234567890"
    description  = "Cache of the orders app"
    tags         = { Team = "orders", Name = "wrong" }
  }

  assert {
    condition     = aws_dax_cluster.this.cluster_name == "a2345678901234567890" && aws_dax_subnet_group.this.name == "a2345678901234567890" && aws_dax_parameter_group.this.name == "a2345678901234567890" && aws_dax_cluster.this.description == "Cache of the orders app"
    error_message = "cluster_name with 20 characters must reach all three resources."
  }

  assert {
    condition     = aws_dax_cluster.this.tags["Team"] == "orders" && aws_dax_cluster.this.tags["Name"] == "shop-prod-orders-and-customers" && startswith(module.role[0].name, "shop-prod-orders-and-customers-dax-tables")
    error_message = "Tag and role must keep the full name, and the governance tags must win."
  }
}

run "one_subnet" {
  command = apply

  variables {
    node_type  = "dax.t3.small"
    subnet_ids = ["subnet-0a1b2c3d"]
  }

  assert {
    condition     = aws_dax_cluster.this.replication_factor == 1 && aws_dax_cluster.this.node_type == "dax.t3.small"
    error_message = "By default there is one node, and one subnet is enough for it."
  }
}

run "three_nodes" {
  command = apply

  variables {
    node_count = 3
  }

  assert {
    condition     = aws_dax_cluster.this.replication_factor == 3 && length(aws_dax_subnet_group.this.subnet_ids) == 3
    error_message = "Three nodes turn on high availability."
  }
}

run "most_nodes" {
  command = apply

  variables {
    node_type  = "dax.r5.24xlarge"
    node_count = 11
    subnet_ids = [for number in range(10, 30) : "subnet-0a1b2c3d4e5f600${number}"]
  }

  assert {
    condition     = aws_dax_cluster.this.replication_factor == 11 && length(aws_dax_subnet_group.this.subnet_ids) == 20
    error_message = "11 nodes and 20 subnets are the most."
  }
}

run "times" {
  command = apply

  variables {
    item_ttl_seconds   = 0
    query_ttl_seconds  = 0.001
    maintenance_window = "sun:23:30-mon:00:30"
  }

  assert {
    condition     = { for parameter in aws_dax_parameter_group.this.parameters : parameter.name => parameter.value } == { query-ttl-millis = "1", record-ttl-millis = "0" } && aws_dax_cluster.this.maintenance_window == "sun:23:30-mon:00:30"
    error_message = "Seconds must become milliseconds, and a window may go over the end of the week."
  }
}

run "long_times" {
  command = apply

  variables {
    item_ttl_seconds   = 2592000
    maintenance_window = "wed:05:00-thu:05:00"
  }

  assert {
    condition     = contains([for parameter in aws_dax_parameter_group.this.parameters : parameter.value], "2592000000") && aws_dax_cluster.this.maintenance_window == "wed:05:00-thu:05:00"
    error_message = "A long TTL must be a plain number, and a window may have 24 hours."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      thresholds    = { connections = 500, errors = 10, evicted_bytes = 1000000, hit_rate = 60, cpu = 70 }
    }
  }


  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["connections", "cpu", "errors", "evicted_bytes", "faults", "hit_rate", "memory", "network_in", "network_out", "throttled"])
    error_message = "All alarms must exist, except the one for dax.t3."
  }

  assert {
    condition = {
      for key, alarm in local.alarms : key => [alarm.metric_name, alarm.statistic, alarm.threshold, alarm.period, alarm.evaluation_periods, alarm.treat_missing_data] if key != "hit_rate"
      } == {
      connections   = ["ClientConnections", "Maximum", 500, 300, 3, "notBreaching"]
      cpu           = ["CPUUtilization", "Maximum", 70, 300, 3, "missing"]
      errors        = ["ErrorRequestCount", "Sum", 10, 300, 3, "notBreaching"]
      evicted_bytes = ["EvictedSize", "Sum", 1000000, 300, 3, "notBreaching"]
      faults        = ["FaultRequestCount", "Sum", 0, 60, 1, "notBreaching"]
      memory        = ["CacheMemoryUtilization", "Maximum", 90, 300, 3, "missing"]
      network_in    = ["BaselineNetworkBytesInUtilization", "Maximum", 80, 300, 3, "notBreaching"]
      network_out   = ["BaselineNetworkBytesOutUtilization", "Maximum", 80, 300, 3, "notBreaching"]
      throttled     = ["ThrottledRequestCount", "Sum", 0, 300, 3, "notBreaching"]
    }
    error_message = "Each alarm must watch its metric with the right numbers."
  }

  assert {
    condition     = alltrue([for key, alarm in local.alarms : alarm.namespace == "AWS/DAX" && alarm.comparison_operator == "GreaterThanThreshold" && alarm.dimensions == { ClusterId = "shop-prod-orders" } if key != "hit_rate"])
    error_message = "Each alarm must watch only this cluster."
  }

  assert {
    condition     = local.alarms.hit_rate.threshold == 60 && local.alarms.hit_rate.comparison_operator == "LessThanThreshold" && alltrue([for id, metric in { item_hits = "ItemCacheHits", item_misses = "ItemCacheMisses", query_hits = "QueryCacheHits", query_misses = "QueryCacheMisses" } : local.alarms.hit_rate.metric_queries[id].metric_name == metric && local.alarms.hit_rate.metric_queries[id].dimensions["ClusterId"] == "shop-prod-orders"])
    error_message = "hit_rate must compare the hits with all reads of this cluster."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  assert {
    condition     = length(output.alarm_arns) == 0 && output.arn == run.options_on.arn
    error_message = "Alarms and messages must go, and the cluster must stay."
  }
}

run "alarms_disabled" {
  command = apply

  variables {
    node_type = "dax.t3.medium"
    alarms    = { create = true, disabled = ["cpu", "errors", "network_in"], thresholds = { errors = 1, surplus_credits = 5 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["faults", "memory", "network_out", "surplus_credits", "throttled"]) && local.alarms.surplus_credits.threshold == 5 && local.alarms.surplus_credits.metric_name == "CPUSurplusCreditsCharged"
    error_message = "disabled must win over thresholds, and dax.t3 has an alarm for extra credits."
  }
}

run "own_role" {
  command = apply

  variables {
    tables = {}
    role   = { arn = "arn:aws:iam::111122223333:role/teams/own-cache" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_dax_cluster.this.iam_role_arn == "arn:aws:iam::111122223333:role/teams/own-cache" && output.role_arn == "arn:aws:iam::111122223333:role/teams/own-cache"
    error_message = "With your own role the module must make none."
  }
}

run "china" {
  command = apply

  providers = {
    aws = aws.china
  }

  variables {
    tables = { orders = { arn = "arn:aws-cn:dynamodb:cn-north-1:111122223333:table/shop-prod-orders", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  assert {
    condition     = local.role_statements[0].Resource == ["arn:aws-cn:dynamodb:cn-north-1:111122223333:table/shop-prod-orders"] && local.role_statements[1].Condition.StringEquals["kms:ViaService"] == "dynamodb.cn-north-1.amazonaws.com.cn"
    error_message = "The module must work in the China partition."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_application_first_character" {
  command = plan

  variables {
    application  = "_shop"
    cluster_name = "orders"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name         = "orders-"
    cluster_name = "orders"
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name         = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    cluster_name = "orders"
  }

  expect_failures = [var.name]
}

run "wrong_default_cluster_name_too_long" {
  command = plan

  variables {
    name = "orders-and-customers"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_default_cluster_name_with_digit" {
  command = plan

  variables {
    application = "1shop"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_too_long" {
  command = plan

  variables {
    cluster_name = "a23456789012345678901"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_double_hyphen" {
  command = plan

  variables {
    cluster_name = "shop--orders"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_uppercase" {
  command = plan

  variables {
    cluster_name = "Shop"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_hyphen_at_end" {
  command = plan

  variables {
    cluster_name = "shop-"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_cluster_name_empty" {
  command = plan

  variables {
    cluster_name = ""
    application  = "1shop"
  }

  expect_failures = [var.cluster_name]
}

run "wrong_tags_too_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag-${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:team" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "wrong_description_long" {
  command = plan

  variables {
    description = join("", [for number in range(256) : "x"])
  }

  expect_failures = [var.description]
}

run "wrong_node_type_unknown" {
  command = plan

  variables {
    node_type = "cache.r7g.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_type_r3" {
  command = plan

  variables {
    node_type = "dax.r3.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_type_r4" {
  command = plan

  variables {
    node_type = "dax.r4.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_type_t2" {
  command = plan

  variables {
    node_type = "dax.t2.small"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_type_size" {
  command = plan

  variables {
    node_type = "dax.t3.large"
  }

  expect_failures = [var.node_type]
}

run "wrong_node_count_zero" {
  command = plan

  variables {
    node_count = 0
  }

  expect_failures = [var.node_count]
}

run "wrong_node_count_twelve" {
  command = plan

  variables {
    node_count = 12
  }

  expect_failures = [var.node_count]
}

run "wrong_node_count_half" {
  command = plan

  variables {
    node_count = 1.5
  }

  expect_failures = [var.node_count]
}

run "wrong_subnet_id" {
  command = plan

  variables {
    subnet_ids = ["subnet-1", "subnet-0a1b2c3d"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_none" {
  command = plan

  variables {
    subnet_ids = []
    node_count = 1
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_twice" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d", "subnet-0a1b2c3d"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_too_many" {
  command = plan

  variables {
    subnet_ids = [for number in range(10, 31) : "subnet-0a1b2c3d4e5f600${number}"]
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_subnets_one_for_two_nodes" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d"]
    node_count = 2
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_security_groups_none" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_security_group_id" {
  command = plan

  variables {
    security_group_ids = ["default"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_security_group_twice" {
  command = plan

  variables {
    security_group_ids = ["sg-0a1b2c3d", "sg-0a1b2c3d"]
  }

  expect_failures = [var.security_group_ids]
}

run "wrong_tables_none" {
  command = plan

  variables {
    tables = {}
  }

  expect_failures = [var.tables]
}

run "wrong_tables_too_many" {
  command = plan

  variables {
    tables = { for number in range(501) : "t${number}" => { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders-${number}" } }
  }

  expect_failures = [var.tables]
}

run "wrong_tables_with_role" {
  command = plan

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/own" }
  }

  expect_failures = [var.tables]
}

run "wrong_table_null" {
  command = plan

  variables {
    tables = { orders = null }
  }

  expect_failures = [var.tables]
}

run "wrong_table_index_arn" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders/index/by-customer" } }
  }

  expect_failures = [var.tables]
}

run "wrong_table_wildcard" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/*" } }
  }

  expect_failures = [var.tables]
}

run "wrong_table_access" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", access = "write" } }
  }

  expect_failures = [var.tables]
}

run "wrong_table_index_wildcard" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", indexes = ["*"] } }
  }

  expect_failures = [var.tables]
}

run "wrong_table_key_alias" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders" } }
  }

  expect_failures = [var.tables]
}

run "wrong_table_other_account" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:444455556666:table/orders" } }
  }

  expect_failures = [aws_dax_cluster.this]
}

run "wrong_table_other_region" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } }
  }

  expect_failures = [aws_dax_cluster.this]
}

run "wrong_table_key_other_region" {
  command = plan

  variables {
    tables = { orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-prod-orders", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [aws_dax_cluster.this]
}

run "wrong_role_arn" {
  command = plan

  variables {
    tables = {}
    role   = { arn = "own-cache" }
  }

  expect_failures = [var.role]
}

run "wrong_role_with_policies" {
  command = plan

  variables {
    tables              = {}
    role                = { arn = "arn:aws:iam::111122223333:role/own" }
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [var.role]
}

run "wrong_role_with_boundary" {
  command = plan

  variables {
    tables                   = {}
    role                     = { arn = "arn:aws:iam::111122223333:role/own" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  expect_failures = [var.role]
}

run "wrong_role_other_account" {
  command = plan

  variables {
    tables = {}
    role   = { arn = "arn:aws:iam::444455556666:role/own" }
  }

  expect_failures = [aws_dax_cluster.this]
}

run "wrong_managed_policy" {
  command = plan

  variables {
    managed_policy_arns = ["ReadOnlyAccess"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_item_ttl_negative" {
  command = plan

  variables {
    item_ttl_seconds = -1
  }

  expect_failures = [var.item_ttl_seconds]
}

run "wrong_item_ttl_too_fine" {
  command = plan

  variables {
    item_ttl_seconds = 0.0005
  }

  expect_failures = [var.item_ttl_seconds]
}

run "wrong_query_ttl_negative" {
  command = plan

  variables {
    query_ttl_seconds = -1
  }

  expect_failures = [var.query_ttl_seconds]
}

run "wrong_query_ttl_too_fine" {
  command = plan

  variables {
    query_ttl_seconds = 1.0005
  }

  expect_failures = [var.query_ttl_seconds]
}

run "wrong_window_format" {
  command = plan

  variables {
    maintenance_window = "Sun:03:00-Sun:04:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_window_hour" {
  command = plan

  variables {
    maintenance_window = "sun:24:00-mon:01:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_window_short" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-sun:03:59"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_window_long" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-mon:03:01"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_window_empty" {
  command = plan

  variables {
    maintenance_window = "sun:03:00-sun:03:00"
  }

  expect_failures = [var.maintenance_window]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["disk"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { disk = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold_negative" {
  command = plan

  variables {
    alarms = { thresholds = { errors = -1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold_percent" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 101 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold_null" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = null } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_credits_without_t3" {
  command = plan

  variables {
    alarms = { thresholds = { surplus_credits = 1 } }
  }

  expect_failures = [var.alarms]
}

run "reject_table_twice" {
  command = plan

  variables {
    tables = {
      a = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders", access = "read" }
      b = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders", access = "read_write" }
    }
  }

  expect_failures = [var.tables]
}
