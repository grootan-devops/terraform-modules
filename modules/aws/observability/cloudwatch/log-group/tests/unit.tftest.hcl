# Every run uses the mock provider; nothing reaches AWS. Plan runs come first. Values the provider
# computes (ARNs, IDs) are unknown at plan, so the command = apply runs at the end of the file read
# them from the mock. Targets the latest Terraform release.

variables {
  application    = "orders"
  environment    = "dev"
  name           = "api"
  log_group_name = "/aws/lambda/orders-api"
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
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

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "111122223333"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "us-east-1"
    }
  }

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  override_data {
    target = data.aws_cloudwatch_log_data_protection_policy_document.this
    values = {
      json = "{\"Name\":\"orders-dev-api\",\"Version\":\"2021-06-01\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      id  = "/aws/lambda/orders-api"
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api"
    }
  }

  mock_resource "aws_cloudwatch_log_stream" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api:log-stream:mocked"
    }
  }

  mock_resource "aws_cloudwatch_log_anomaly_detector" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:anomaly-detector:00000000-0000-0000-0000-000000000000"
    }
  }
}

# Positive runs

run "defaults" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.this.name == "/aws/lambda/orders-api"
    error_message = "The log group must be named by log_group_name."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 7
    error_message = "Default retention must be 7 days."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.log_group_class == "STANDARD"
    error_message = "Default class must be STANDARD."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.kms_key_id == var.kms_key_arn
    error_message = "kms_key_id must equal kms_key_arn."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.deletion_protection_enabled == false && aws_cloudwatch_log_group.this.skip_destroy == false
    error_message = "Protection flags must default to false."
  }

  assert {
    condition = aws_cloudwatch_log_group.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-api"
      ManagedBy   = "Terraform"
    })
    error_message = "The log group must carry exactly the four governance tags by default."
  }

  assert {
    condition = alltrue([
      length(aws_cloudwatch_log_resource_policy.this) == 0,
      length(aws_cloudwatch_log_data_protection_policy.this) == 0,
      length(data.aws_cloudwatch_log_data_protection_policy_document.this) == 0,
      length(aws_cloudwatch_log_index_policy.this) == 0,
      length(aws_cloudwatch_log_anomaly_detector.this) == 0,
      length(aws_cloudwatch_log_metric_filter.this) == 0,
      length(aws_cloudwatch_log_subscription_filter.this) == 0,
      length(aws_cloudwatch_log_stream.this) == 0,
    ])
    error_message = "No child resource may be planned by default."
  }

  assert {
    condition     = output.name == "/aws/lambda/orders-api"
    error_message = "Output name must be the log group name."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "Output kms_key_arn must echo the caller's key."
  }

  assert {
    condition     = length(output.log_stream_arns) == 0 && length(output.metric_filter_names) == 0 && length(output.subscription_filter_names) == 0
    error_message = "Map outputs must be empty by default."
  }

  assert {
    condition     = output.anomaly_detector_arn == null
    error_message = "anomaly_detector_arn must be null when the detector is off."
  }
}

run "tags_merge" {
  command = plan

  variables {
    tags = {
      Team        = "payments"
      Name        = "caller-name"
      ManagedBy   = "someone"
      Environment = "prod"
      Application = "other"
    }
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.tags["Team"] == "payments"
    error_message = "Caller tags must be kept."
  }

  assert {
    condition = alltrue([
      aws_cloudwatch_log_group.this.tags["Name"] == "orders-dev-api",
      aws_cloudwatch_log_group.this.tags["ManagedBy"] == "Terraform",
      aws_cloudwatch_log_group.this.tags["Environment"] == "dev",
      aws_cloudwatch_log_group.this.tags["Application"] == "orders",
    ])
    error_message = "Governance tags must win over caller tags."
  }
}

run "environment_dev" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 7 && aws_cloudwatch_log_group.this.log_group_class == "STANDARD" && aws_cloudwatch_log_group.this.deletion_protection_enabled == false
    error_message = "dev settings must be the defaults."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 7 && aws_cloudwatch_log_group.this.log_group_class == "STANDARD" && aws_cloudwatch_log_group.this.deletion_protection_enabled == false
    error_message = "prod must get the same settings as dev; environment is a label only."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.tags["Environment"] == "prod" && aws_cloudwatch_log_group.this.tags["Name"] == "orders-prod-api"
    error_message = "environment must reach the Environment and Name tags."
  }
}

run "retention_1" {
  command = plan

  variables {
    retention_in_days = 1
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 1
    error_message = "retention_in_days 1 must be accepted."
  }
}

run "retention_365" {
  command = plan

  variables {
    retention_in_days = 365
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 365
    error_message = "retention_in_days 365 must be accepted."
  }
}

run "retention_3653" {
  command = plan

  variables {
    retention_in_days = 3653
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 3653
    error_message = "retention_in_days 3653 must be accepted."
  }
}

run "retention_never_expire" {
  command = plan

  variables {
    retention_in_days = 0
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 0
    error_message = "retention_in_days 0 (never expire) must be accepted."
  }
}

run "delivery_class" {
  command = plan

  variables {
    log_group_class = "DELIVERY"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.log_group_class == "DELIVERY" && aws_cloudwatch_log_group.this.retention_in_days == null
    error_message = "DELIVERY must send no retention."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.kms_key_id == var.kms_key_arn
    error_message = "DELIVERY must still pass the key."
  }
}

run "infrequent_access" {
  command = plan

  variables {
    log_group_class = "INFREQUENT_ACCESS"
    log_streams     = ["app"]
    data_protection = {
      create           = true
      data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
    }
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.log_group_class == "INFREQUENT_ACCESS" && aws_cloudwatch_log_group.this.retention_in_days == 7
    error_message = "INFREQUENT_ACCESS with compatible children must pass and keep retention."
  }

  assert {
    condition     = length(aws_cloudwatch_log_stream.this) == 1 && length(aws_cloudwatch_log_data_protection_policy.this) == 1
    error_message = "Log streams and data protection are allowed with INFREQUENT_ACCESS."
  }
}

run "protection" {
  command = plan

  variables {
    protection = {
      deletion_protection_enabled = true
      skip_destroy                = true
    }
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.deletion_protection_enabled == true && aws_cloudwatch_log_group.this.skip_destroy == true
    error_message = "Both protection flags must reach the log group."
  }
}

run "multi_region_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234567890abcdef1234567890abcdef"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = true
    }
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.kms_key_id == var.kms_key_arn && output.kms_key_arn == var.kms_key_arn
    error_message = "A multi-Region key ARN (key/mrk-...) must be accepted and reach the log group."
  }
}

run "producers" {
  command = plan

  variables {
    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = ["111122223333"]
        source_arns     = ["arn:aws:logs:us-east-1:111122223333:delivery-source:*"]
      }
      route53 = {
        service         = "route53.amazonaws.com"
        source_accounts = ["111122223333"]
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_resource_policy.this) == 1
    error_message = "Producers must give exactly one resource policy."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_log_resource_policy.this[0].policy_document).Version == "2012-10-17"
    error_message = "The resource policy must set Version 2012-10-17."
  }

  assert {
    condition     = [for statement in jsondecode(aws_cloudwatch_log_resource_policy.this[0].policy_document).Statement : statement.Sid] == ["Producerdelivery", "Producerroute53"]
    error_message = "Each producer must give one statement with Sid Producer<key>."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_cloudwatch_log_resource_policy.this[0].policy_document).Statement :
      statement.Effect == "Allow" && statement.Action == ["logs:CreateLogStream", "logs:PutLogEvents"] && statement.Resource == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api:log-stream:*"
    ])
    error_message = "Statements must allow only CreateLogStream and PutLogEvents on the group's log streams."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_log_resource_policy.this[0].policy_document).Statement[0].Condition == {
      StringEquals = { "aws:SourceAccount" = ["111122223333"] }
      ArnLike      = { "aws:SourceArn" = ["arn:aws:logs:us-east-1:111122223333:delivery-source:*"] }
    }
    error_message = "The delivery statement must carry both source conditions."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_log_resource_policy.this[0].policy_document).Statement[1].Condition == {
      StringEquals = { "aws:SourceAccount" = ["111122223333"] }
    }
    error_message = "A producer with only source_accounts must carry only the SourceAccount condition."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_log_resource_policy.this[0].policy_document).Statement[1].Principal == { Service = "route53.amazonaws.com" }
    error_message = "The principal must be the producer's service."
  }
}

run "metric_filters" {
  command = plan

  variables {
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
        default_value    = 0
        unit             = "Count"
      }
      latency = {
        pattern                   = "{ $.latency = * }"
        metric_name               = "Latency"
        metric_namespace          = "Orders/Api"
        metric_value              = "$.latency"
        dimensions                = { Route = "$.route" }
        unit                      = "Milliseconds"
        apply_on_transformed_logs = true
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_log_metric_filter.this["errors"].name == "orders-dev-api-errors" && aws_cloudwatch_log_metric_filter.this["latency"].name == "orders-dev-api-latency"
    error_message = "Metric filters must be named <rendered_name>-<key>."
  }

  assert {
    condition     = aws_cloudwatch_log_metric_filter.this["errors"].log_group_name == "/aws/lambda/orders-api" && aws_cloudwatch_log_metric_filter.this["errors"].pattern == "ERROR"
    error_message = "Metric filter must target the log group with the given pattern."
  }

  assert {
    condition = alltrue([
      aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].name == "ErrorCount",
      aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].namespace == "Orders/Api",
      aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].value == "1",
      aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].default_value == "0",
      aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].unit == "Count",
      aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].dimensions == null,
    ])
    error_message = "The errors transformation must reach the resource."
  }

  assert {
    condition = alltrue([
      aws_cloudwatch_log_metric_filter.this["latency"].metric_transformation[0].dimensions == tomap({ Route = "$.route" }),
      aws_cloudwatch_log_metric_filter.this["latency"].metric_transformation[0].default_value == null,
      aws_cloudwatch_log_metric_filter.this["latency"].apply_on_transformed_logs == true,
    ])
    error_message = "The latency transformation must reach the resource."
  }

  assert {
    condition     = output.metric_filter_names == { errors = "orders-dev-api-errors", latency = "orders-dev-api-latency" }
    error_message = "metric_filter_names must be keyed by the input keys."
  }
}

run "subscription_filters" {
  command = plan

  variables {
    subscription_filters = {
      kinesis = {
        destination_arn    = "arn:aws:kinesis:us-east-1:111122223333:stream/central-logs"
        role_arn           = "arn:aws:iam::111122223333:role/cwl-to-kinesis"
        filter_pattern     = "ERROR"
        distribution       = "Random"
        emit_system_fields = ["@aws.account", "@aws.region"]
      }
      firehose = {
        destination_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/archive"
        role_arn        = "arn:aws:iam::111122223333:role/cwl-to-firehose"
      }
      lambda = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
      }
      central = {
        destination_arn = "arn:aws:logs:us-east-1:444455556666:destination:central"
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_log_subscription_filter.this["kinesis"].name == "orders-dev-api-kinesis" && aws_cloudwatch_log_subscription_filter.this["kinesis"].log_group_name == "/aws/lambda/orders-api"
    error_message = "Subscription filters must be named <rendered_name>-<key> on the log group."
  }

  assert {
    condition = alltrue([
      aws_cloudwatch_log_subscription_filter.this["kinesis"].destination_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/central-logs",
      aws_cloudwatch_log_subscription_filter.this["kinesis"].role_arn == "arn:aws:iam::111122223333:role/cwl-to-kinesis",
      aws_cloudwatch_log_subscription_filter.this["kinesis"].filter_pattern == "ERROR",
      aws_cloudwatch_log_subscription_filter.this["kinesis"].distribution == "Random",
      aws_cloudwatch_log_subscription_filter.this["kinesis"].emit_system_fields == toset(["@aws.account", "@aws.region"]),
    ])
    error_message = "The kinesis filter arguments must reach the resource."
  }

  assert {
    condition     = aws_cloudwatch_log_subscription_filter.this["lambda"].filter_pattern == "" && aws_cloudwatch_log_subscription_filter.this["lambda"].apply_on_transformed_logs == false
    error_message = "filter_pattern must default to empty (all events)."
  }

  assert {
    condition     = output.subscription_filter_names == { central = "orders-dev-api-central", firehose = "orders-dev-api-firehose", kinesis = "orders-dev-api-kinesis", lambda = "orders-dev-api-lambda" }
    error_message = "subscription_filter_names must be keyed by the input keys."
  }
}

run "log_streams" {
  command = plan

  variables {
    log_streams = ["app", "audit"]
  }

  assert {
    condition     = aws_cloudwatch_log_stream.this["app"].name == "app" && aws_cloudwatch_log_stream.this["audit"].log_group_name == "/aws/lambda/orders-api"
    error_message = "Each stream must be created in the log group under its own name."
  }

  assert {
    condition     = keys(output.log_stream_arns) == ["app", "audit"]
    error_message = "log_stream_arns must be keyed by stream name."
  }
}

run "index_policy" {
  command = plan

  variables {
    index_policy = {
      create = true
      fields = {
        RequestId = {}
        Status    = { type = "FACET" }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_index_policy.this) == 1 && aws_cloudwatch_log_index_policy.this[0].log_group_name == "/aws/lambda/orders-api"
    error_message = "One index policy must be planned on the log group."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_log_index_policy.this[0].policy_document) == {
      FieldsV2 = {
        RequestId = { type = "FIELD_INDEX" }
        Status    = { type = "FACET" }
      }
    }
    error_message = "The index policy must render FieldsV2 only."
  }
}

run "data_protection" {
  command = plan

  variables {
    data_protection = {
      create           = true
      description      = "Mask e-mail addresses and order tokens"
      data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress", "order_token"]
      audit_destinations = {
        s3_bucket = "audit-findings"
      }
      custom_data_identifiers = {
        order_token = "ord_[a-z0-9]{16}"
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_data_protection_policy.this) == 1 && aws_cloudwatch_log_data_protection_policy.this[0].log_group_name == "/aws/lambda/orders-api"
    error_message = "One data protection policy must be planned on the log group."
  }

  assert {
    condition     = aws_cloudwatch_log_data_protection_policy.this[0].policy_document == data.aws_cloudwatch_log_data_protection_policy_document.this[0].json
    error_message = "The policy must come from the document data source."
  }

  assert {
    condition = alltrue([
      length(data.aws_cloudwatch_log_data_protection_policy_document.this[0].statement) == 2,
      data.aws_cloudwatch_log_data_protection_policy_document.this[0].statement[0].sid == "Audit",
      data.aws_cloudwatch_log_data_protection_policy_document.this[0].statement[1].sid == "Deidentify",
      data.aws_cloudwatch_log_data_protection_policy_document.this[0].statement[0].data_identifiers == data.aws_cloudwatch_log_data_protection_policy_document.this[0].statement[1].data_identifiers,
    ])
    error_message = "The document must have an audit and a deidentify statement over the same identifiers."
  }

  assert {
    condition     = data.aws_cloudwatch_log_data_protection_policy_document.this[0].statement[0].operation[0].audit[0].findings_destination[0].s3[0].bucket == "audit-findings"
    error_message = "The audit destination must reach the document."
  }

  assert {
    condition     = data.aws_cloudwatch_log_data_protection_policy_document.this[0].configuration[0].custom_data_identifier[0].name == "order_token"
    error_message = "Custom identifiers must reach the document."
  }

  assert {
    condition     = data.aws_cloudwatch_log_data_protection_policy_document.this[0].name == "orders-dev-api"
    error_message = "The document must be named by the rendered name."
  }
}

run "anomaly_detector" {
  command = plan

  variables {
    anomaly_detector = {
      create               = true
      visibility_days      = 14
      evaluation_frequency = "FIFTEEN_MIN"
    }
  }

  assert {
    condition     = aws_cloudwatch_log_anomaly_detector.this[0].kms_key_id == var.kms_key_arn
    error_message = "The detector must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_cloudwatch_log_anomaly_detector.this[0].enabled == true && aws_cloudwatch_log_anomaly_detector.this[0].anomaly_visibility_time == 14 && aws_cloudwatch_log_anomaly_detector.this[0].evaluation_frequency == "FIFTEEN_MIN"
    error_message = "Detector settings must reach the resource; enabled defaults to true."
  }

  assert {
    condition     = aws_cloudwatch_log_anomaly_detector.this[0].detector_name == "orders-dev-api-anomaly" && aws_cloudwatch_log_anomaly_detector.this[0].tags["Name"] == "orders-dev-api-anomaly" && aws_cloudwatch_log_anomaly_detector.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "The detector must be named and tagged <rendered_name>-anomaly."
  }
}

run "long_name_at_limit" {
  command = plan

  variables {
    name = join("", [for i in range(245) : "n"])
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.this.tags["Name"]) == 256 && length(aws_cloudwatch_log_metric_filter.this["errors"].name) == 263
    error_message = "A rendered name of exactly 256 characters must pass."
  }
}

run "anomaly_detector_name_at_limit" {
  command = plan

  variables {
    name = join("", [for i in range(237) : "n"])
    anomaly_detector = {
      create = true
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_anomaly_detector.this[0].tags["Name"]) == 256
    error_message = "A rendered name of 248 characters must pass with the anomaly detector on."
  }
}

# Negative runs: core inputs

run "environment_invalid" {
  command = plan
  variables {
    environment = "qa"
  }
  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan
  variables {
    application = ""
  }
  expect_failures = [var.application]
}

run "application_colon" {
  command = plan
  variables {
    application = "orders:v2"
  }
  expect_failures = [var.application]
}

run "name_control_character" {
  command = plan
  variables {
    name = "api\u0007"
  }
  expect_failures = [var.name]
}

run "name_colon" {
  command = plan
  variables {
    name = "api:v2"
  }
  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan
  variables {
    tags = { for i in range(47) : "key${i}" => "value" }
  }
  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan
  variables {
    tags = {
      "bad#key" = "value"
    }
  }
  expect_failures = [var.tags]
}

run "tags_bad_value_character" {
  command = plan
  variables {
    tags = {
      Team = "pay#ments"
    }
  }
  expect_failures = [var.tags]
}

run "tags_value_too_long" {
  command = plan
  variables {
    tags = {
      Team = join("", [for i in range(257) : "v"])
    }
  }
  expect_failures = [var.tags]
}

run "application_charset" {
  command = plan
  variables {
    application = "orders&co"
  }
  expect_failures = [var.application]
}

run "name_charset" {
  command = plan
  variables {
    name = "api!"
  }
  expect_failures = [var.name]
}

run "name_rendered_too_long" {
  command = plan
  variables {
    name = join("", [for i in range(400) : "n"])
  }
  expect_failures = [var.name]
}

run "name_rendered_257" {
  command = plan
  variables {
    name = join("", [for i in range(246) : "n"])
  }
  expect_failures = [var.name]
}

run "tags_aws_prefix" {
  command = plan
  variables {
    tags = {
      "aws:owner" = "payments"
    }
  }
  expect_failures = [var.tags]
}

run "log_group_name_empty" {
  command = plan
  variables {
    log_group_name = ""
  }
  expect_failures = [var.log_group_name]
}

run "log_group_name_too_long" {
  command = plan
  variables {
    log_group_name = join("", [for i in range(513) : "a"])
  }
  expect_failures = [var.log_group_name]
}

run "log_group_name_space" {
  command = plan
  variables {
    log_group_name = "/aws/lambda/orders api"
  }
  expect_failures = [var.log_group_name]
}

run "log_group_name_aws_prefix" {
  command = plan
  variables {
    log_group_name = "aws/orders"
  }
  expect_failures = [var.log_group_name]
}

run "kms_key_arn_alias" {
  command = plan
  variables {
    kms_key_arn = "alias/orders"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_arn_key_id" {
  command = plan
  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_arn_malformed" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
  }
  expect_failures = [var.kms_key_arn]
}

run "retention_invalid" {
  command = plan
  variables {
    retention_in_days = 6
  }
  expect_failures = [var.retention_in_days]
}

run "class_essentials" {
  command = plan
  variables {
    log_group_class = "ESSENTIALS"
  }
  expect_failures = [var.log_group_class]
}

# Negative runs: producers

run "producers_bad_service" {
  command = plan
  variables {
    producers = {
      evil = {
        service         = "evil.example.com"
        source_accounts = ["111122223333"]
      }
    }
  }
  expect_failures = [var.producers]
}

run "producers_no_source" {
  command = plan
  variables {
    producers = {
      delivery = {
        service = "delivery.logs.amazonaws.com"
      }
    }
  }
  expect_failures = [var.producers]
}

run "producers_bad_account" {
  command = plan
  variables {
    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = ["1234"]
      }
    }
  }
  expect_failures = [var.producers]
}

run "producers_bad_source_arn" {
  command = plan
  variables {
    producers = {
      delivery = {
        service     = "delivery.logs.amazonaws.com"
        source_arns = ["not-an-arn"]
      }
    }
  }
  expect_failures = [var.producers]
}

run "producers_key_underscore" {
  command = plan
  variables {
    producers = {
      log_delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = ["111122223333"]
      }
    }
  }
  expect_failures = [var.producers]
}

run "producers_policy_too_large" {
  command = plan
  variables {
    producers = {
      cloudfront = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = ["111122223333"]
        source_arns     = [for i in range(250) : "arn:aws:logs:us-east-1:111122223333:delivery-source:source-${i}-${join("", [for j in range(180) : "x"])}"]
      }
    }
  }
  expect_failures = [aws_cloudwatch_log_resource_policy.this]
}

# Negative runs: log streams

run "log_streams_colon" {
  command = plan
  variables {
    log_streams = ["app:1"]
  }
  expect_failures = [var.log_streams]
}

run "log_streams_asterisk" {
  command = plan
  variables {
    log_streams = ["app*"]
  }
  expect_failures = [var.log_streams]
}

# Negative runs: metric filters

run "metric_filters_bad_key" {
  command = plan
  variables {
    metric_filters = {
      Errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_too_many" {
  command = plan
  variables {
    metric_filters = {
      for i in range(101) : "filter${i}" => {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_pattern_too_long" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = format("%01025d", 0)
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_dollar_in_name" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "Error$Count"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_empty_value" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = ""
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_four_dimensions" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "{ $.level = \"ERROR\" }"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
        dimensions       = { A = "$.a", B = "$.b", C = "$.c", D = "$.d" }
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_dimension_name_too_long" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "{ $.level = \"ERROR\" }"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
        dimensions       = { (join("", [for i in range(256) : "d"])) = "$.route" }
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_dimension_value_too_long" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "{ $.level = \"ERROR\" }"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
        dimensions       = { Route = "$.${join("", [for i in range(254) : "r"])}" }
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_dimensions_with_default" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "{ $.level = \"ERROR\" }"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
        default_value    = 0
        dimensions       = { Route = "$.route" }
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_bad_unit" {
  command = plan
  variables {
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
        unit             = "Furlongs"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_infrequent_access" {
  command = plan
  variables {
    log_group_class = "INFREQUENT_ACCESS"
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

run "metric_filters_delivery" {
  command = plan
  variables {
    log_group_class = "DELIVERY"
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
    }
  }
  expect_failures = [var.metric_filters]
}

# Negative runs: subscription filters

run "subscription_filters_bad_key" {
  command = plan
  variables {
    subscription_filters = {
      "to-lambda" = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_too_many" {
  command = plan
  variables {
    subscription_filters = {
      for i in range(6) : "lambda${i}" => {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper-${i}"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_bad_destination" {
  command = plan
  variables {
    subscription_filters = {
      sns = {
        destination_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_pattern_too_long" {
  command = plan
  variables {
    subscription_filters = {
      lambda = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
        filter_pattern  = format("%01025d", 0)
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_kinesis_without_role" {
  command = plan
  variables {
    subscription_filters = {
      kinesis = {
        destination_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/central-logs"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_lambda_with_role" {
  command = plan
  variables {
    subscription_filters = {
      lambda = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
        role_arn        = "arn:aws:iam::111122223333:role/cwl-to-lambda"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_firehose_without_role" {
  command = plan
  variables {
    subscription_filters = {
      firehose = {
        destination_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/archive"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_logs_destination_with_role" {
  command = plan
  variables {
    subscription_filters = {
      central = {
        destination_arn = "arn:aws:logs:us-east-1:444455556666:destination:central"
        role_arn        = "arn:aws:iam::111122223333:role/cwl-to-destination"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_foreign_account" {
  command = plan
  variables {
    subscription_filters = {
      kinesis = {
        destination_arn = "arn:aws:kinesis:us-east-1:444455556666:stream/central-logs"
        role_arn        = "arn:aws:iam::111122223333:role/cwl-to-kinesis"
      }
    }
  }
  expect_failures = [aws_cloudwatch_log_subscription_filter.this]
}

run "subscription_filters_destination_other_region" {
  command = plan
  variables {
    subscription_filters = {
      central = {
        destination_arn = "arn:aws:logs:eu-west-1:444455556666:destination:central"
      }
    }
  }
  expect_failures = [aws_cloudwatch_log_subscription_filter.this]
}

run "subscription_filters_bad_role_arn" {
  command = plan
  variables {
    subscription_filters = {
      kinesis = {
        destination_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/central-logs"
        role_arn        = "arn:aws:iam::111122223333:user/cwl"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_bad_distribution" {
  command = plan
  variables {
    subscription_filters = {
      lambda = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
        distribution    = "RoundRobin"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_bad_system_field" {
  command = plan
  variables {
    subscription_filters = {
      lambda = {
        destination_arn    = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
        emit_system_fields = ["@aws.account", "@aws.partition"]
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

run "subscription_filters_not_standard" {
  command = plan
  variables {
    log_group_class = "INFREQUENT_ACCESS"
    subscription_filters = {
      lambda = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

# Negative runs: data protection

run "data_protection_no_identifiers" {
  command = plan
  variables {
    data_protection = {
      create = true
    }
  }
  expect_failures = [var.data_protection]
}

run "data_protection_bad_identifier" {
  command = plan
  variables {
    data_protection = {
      create           = true
      data_identifiers = ["EmailAddress"]
    }
  }
  expect_failures = [var.data_protection]
}

run "data_protection_too_many_custom" {
  command = plan
  variables {
    data_protection = {
      create                  = true
      data_identifiers        = ["custom0"]
      custom_data_identifiers = { for i in range(11) : "custom${i}" => "id-[0-9]{${i + 1}}" }
    }
  }
  expect_failures = [var.data_protection]
}

run "data_protection_regex_too_long" {
  command = plan
  variables {
    data_protection = {
      create                  = true
      data_identifiers        = ["order_token"]
      custom_data_identifiers = { order_token = join("", [for i in range(201) : "a"]) }
    }
  }
  expect_failures = [var.data_protection]
}

run "data_protection_bad_custom_key" {
  command = plan
  variables {
    data_protection = {
      create                  = true
      data_identifiers        = ["OrderToken"]
      custom_data_identifiers = { OrderToken = "ord_[a-z0-9]{16}" }
    }
  }
  expect_failures = [var.data_protection]
}

run "data_protection_policy_too_large" {
  command = plan
  variables {
    data_protection = {
      create           = true
      data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
    }
  }
  override_data {
    target = data.aws_cloudwatch_log_data_protection_policy_document.this
    values = {
      json = <<-EOT
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
        01234567890123456789012345678901234567890123456789012345678901234567890123456789
      EOT
    }
  }
  expect_failures = [aws_cloudwatch_log_data_protection_policy.this]
}

# Negative runs: index policy

run "index_policy_no_fields" {
  command = plan
  variables {
    index_policy = {
      create = true
    }
  }
  expect_failures = [var.index_policy]
}

run "index_policy_too_many_fields" {
  command = plan
  variables {
    index_policy = {
      create = true
      fields = { for i in range(21) : "field${i}" => {} }
    }
  }
  expect_failures = [var.index_policy]
}

run "index_policy_name_too_long" {
  command = plan
  variables {
    index_policy = {
      create = true
      fields = { (join("", [for i in range(101) : "f"])) = {} }
    }
  }
  expect_failures = [var.index_policy]
}

run "index_policy_bad_type" {
  command = plan
  variables {
    index_policy = {
      create = true
      fields = { RequestId = { type = "BTREE" } }
    }
  }
  expect_failures = [var.index_policy]
}

run "index_policy_not_standard" {
  command = plan
  variables {
    log_group_class = "INFREQUENT_ACCESS"
    index_policy = {
      create = true
      fields = { RequestId = {} }
    }
  }
  expect_failures = [var.index_policy]
}

# Negative runs: anomaly detector

run "anomaly_detector_visibility_low" {
  command = plan
  variables {
    anomaly_detector = {
      create          = true
      visibility_days = 6
    }
  }
  expect_failures = [var.anomaly_detector]
}

run "anomaly_detector_visibility_high" {
  command = plan
  variables {
    anomaly_detector = {
      create          = true
      visibility_days = 91
    }
  }
  expect_failures = [var.anomaly_detector]
}

run "anomaly_detector_bad_frequency" {
  command = plan
  variables {
    anomaly_detector = {
      create               = true
      evaluation_frequency = "TWO_HOURS"
    }
  }
  expect_failures = [var.anomaly_detector]
}

run "anomaly_detector_pattern_too_long" {
  command = plan
  variables {
    anomaly_detector = {
      create         = true
      filter_pattern = format("%01025d", 0)
    }
  }
  expect_failures = [var.anomaly_detector]
}

run "anomaly_detector_rendered_name_too_long" {
  command = plan
  variables {
    name = join("", [for i in range(240) : "n"])
    anomaly_detector = {
      create = true
    }
  }
  expect_failures = [var.anomaly_detector]
}

run "anomaly_detector_rendered_name_249" {
  command = plan
  variables {
    name = join("", [for i in range(238) : "n"])
    anomaly_detector = {
      create = true
    }
  }
  expect_failures = [var.anomaly_detector]
}

run "anomaly_detector_not_standard" {
  command = plan
  variables {
    log_group_class = "DELIVERY"
    anomaly_detector = {
      create = true
    }
  }
  expect_failures = [var.anomaly_detector]
}

# Negative runs: inline key check (postconditions on data.aws_kms_key.this)

run "kms_key_disabled" {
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

run "kms_key_aws_managed" {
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

run "kms_key_asymmetric" {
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

run "kms_key_sign_verify" {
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

run "kms_key_foreign_account" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_other_region" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_key_other_partition" {
  command = plan
  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws-us-gov"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# Apply runs under the mock (no AWS calls). They come last so their state does not affect the
# plan runs above.
run "apply_defaults" {
  command = apply

  assert {
    condition     = output.id == "/aws/lambda/orders-api" && output.name == "/aws/lambda/orders-api"
    error_message = "Outputs id and name must be the log group name."
  }

  assert {
    condition     = output.arn == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api"
    error_message = "Output arn must be the log group ARN."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "Output kms_key_arn must echo the caller's key after apply."
  }

  assert {
    condition     = length(output.log_stream_arns) == 0 && length(output.metric_filter_names) == 0 && length(output.subscription_filter_names) == 0 && output.anomaly_detector_arn == null
    error_message = "Child outputs must be empty or null by default."
  }
}

run "apply_all_children" {
  command = apply

  variables {
    producers = {
      delivery = {
        service         = "delivery.logs.amazonaws.com"
        source_accounts = ["111122223333"]
      }
    }
    log_streams = ["app", "audit"]
    metric_filters = {
      errors = {
        pattern          = "ERROR"
        metric_name      = "ErrorCount"
        metric_namespace = "Orders/Api"
        metric_value     = "1"
      }
      latency = {
        pattern          = "{ $.latency = * }"
        metric_name      = "Latency"
        metric_namespace = "Orders/Api"
        metric_value     = "$.latency"
        dimensions       = { Route = "$.route" }
      }
    }
    subscription_filters = {
      kinesis = {
        destination_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/central-logs"
        role_arn        = "arn:aws:iam::111122223333:role/cwl-to-kinesis"
      }
      lambda = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
      }
    }
    data_protection = {
      create           = true
      data_identifiers = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
    }
    index_policy = {
      create = true
      fields = {
        RequestId = {}
      }
    }
    anomaly_detector = {
      create = true
    }
  }

  assert {
    condition     = tolist(keys(output.metric_filter_names)) == tolist(keys(var.metric_filters))
    error_message = "metric_filter_names keys must equal metric_filters keys."
  }

  assert {
    condition     = tolist(keys(output.subscription_filter_names)) == tolist(keys(var.subscription_filters))
    error_message = "subscription_filter_names keys must equal subscription_filters keys."
  }

  assert {
    condition     = tolist(keys(output.log_stream_arns)) == sort(tolist(var.log_streams))
    error_message = "log_stream_arns keys must equal log_streams."
  }

  assert {
    condition     = output.log_stream_arns["app"] == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api:log-stream:mocked"
    error_message = "log_stream_arns values must be the stream ARNs."
  }

  assert {
    condition     = output.anomaly_detector_arn == "arn:aws:logs:us-east-1:111122223333:anomaly-detector:00000000-0000-0000-0000-000000000000"
    error_message = "anomaly_detector_arn must be set when the detector is on."
  }

  assert {
    condition     = aws_cloudwatch_log_anomaly_detector.this[0].log_group_arn_list == tolist(["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api"])
    error_message = "The detector must watch exactly this log group."
  }

  assert {
    condition     = aws_cloudwatch_log_resource_policy.this[0].resource_arn == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api"
    error_message = "The resource policy must be scoped to the log group ARN."
  }

  assert {
    condition     = length(aws_cloudwatch_log_data_protection_policy.this) == 1 && length(aws_cloudwatch_log_index_policy.this) == 1
    error_message = "Data protection and index policies must be created."
  }
}
