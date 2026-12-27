variables {
  application    = "orders"
  environment    = "dev"
  name           = "api"
  log_group_name = "/aws/lambda/orders-api"
  kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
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
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "arn:aws:logs:us-east-1:111122223333:scheduled-query:00000000-0000-0000-0000-000000000000" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mock" }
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

run "defaults" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.this.name == "/aws/lambda/orders-api"
    error_message = "The log group must be named by log_group_name."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 3
    error_message = "Default retention must be 3 days."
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
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 3 && aws_cloudwatch_log_group.this.log_group_class == "STANDARD" && aws_cloudwatch_log_group.this.deletion_protection_enabled == false
    error_message = "dev settings must be the defaults."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.retention_in_days == 3 && aws_cloudwatch_log_group.this.log_group_class == "STANDARD" && aws_cloudwatch_log_group.this.deletion_protection_enabled == false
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
    condition     = aws_cloudwatch_log_group.this.log_group_class == "INFREQUENT_ACCESS" && aws_cloudwatch_log_group.this.retention_in_days == 3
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
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper:live"
        function        = true
      }
      central = {
        destination_arn = "arn:aws:logs:us-east-1:000000000000:destination:central"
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

run "anomaly_detector_before_rename" {
  state_key = "rename"
  command   = apply

  variables {
    anomaly_detector = { create = true }
  }

  assert {
    condition     = output.anomaly_detector_arn == "arn:aws:logs:us-east-1:111122223333:anomaly-detector:00000000-0000-0000-0000-000000000000"
    error_message = "The detector must exist."
  }
}

run "anomaly_detector_after_rename" {
  state_key = "rename"
  command   = apply

  variables {
    name             = "web"
    anomaly_detector = { create = true }
  }

  override_resource {
    target = aws_cloudwatch_log_anomaly_detector.this
    values = { arn = "arn:aws:logs:us-east-1:111122223333:anomaly-detector:11111111-1111-1111-1111-111111111111" }
  }

  assert {
    condition     = output.anomaly_detector_arn == "arn:aws:logs:us-east-1:111122223333:anomaly-detector:11111111-1111-1111-1111-111111111111"
    error_message = "AWS cannot rename a detector, so a new name must make a new one."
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

run "environment_invalid" {
  command = plan
  variables {
    environment = "production"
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

run "skip_destroy_with_log_streams" {
  command = plan

  variables {
    log_streams = ["app"]
    protection  = { skip_destroy = true }
  }

  expect_failures = [var.protection]
}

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

run "subscription_filters_bad_key" {
  command = plan
  variables {
    subscription_filters = {
      "to-lambda" = {
        destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper"
        function        = true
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
        function        = true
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
        function        = true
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
        function        = true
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
        destination_arn = "arn:aws:logs:us-east-1:000000000000:destination:central"
        role_arn        = "arn:aws:iam::111122223333:role/cwl-to-destination"
      }
    }
  }
  assert {
    condition     = aws_cloudwatch_log_subscription_filter.this[one(keys(var.subscription_filters))].role_arn == values(var.subscription_filters)[0].role_arn
    error_message = "A destination that allows a whole organization needs the role of the sender."
  }
}

run "subscription_filters_foreign_account" {
  command = plan
  variables {
    subscription_filters = {
      kinesis = {
        destination_arn = "arn:aws:kinesis:us-east-1:000000000000:stream/central-logs"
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
        destination_arn = "arn:aws:logs:eu-west-1:000000000000:destination:central"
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
        function        = true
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
        function           = true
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
        function        = true
      }
    }
  }
  expect_failures = [var.subscription_filters]
}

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
      aws_account_id = "000000000000"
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
        function        = true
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

run "encryption_customer_key" {
  command = plan

  assert {
    condition     = aws_cloudwatch_log_group.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The key of the caller must be used by default."
  }
}

run "encryption_aws_key" {
  command = plan

  variables {
    encryption       = "aws_key"
    kms_key_arn      = null
    anomaly_detector = { create = true }
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.kms_key_id == null && aws_cloudwatch_log_anomaly_detector.this[0].kms_key_id == null && length(data.aws_kms_key.this) == 0
    error_message = "No key must be used or looked up."
  }
}

run "encryption_off_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "encryption_no_key_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "encryption_aws_key_with_key_fails" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "encryption_null" {
  command = plan

  variables {
    encryption = null
  }

  assert {
    condition     = aws_cloudwatch_log_group.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "Null must behave like not set."
  }
}

run "transformer_order" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { delete_keys = ["b"] }, { trim_string = ["a"] }]
  }

  assert {
    condition     = length(aws_cloudwatch_log_transformer.this[0].transformer_config) == 3 && length(aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_json) == 1 && aws_cloudwatch_log_transformer.this[0].transformer_config[1].delete_keys[0].with_keys == tolist(["b"]) && aws_cloudwatch_log_transformer.this[0].transformer_config[2].trim_string[0].with_keys == tolist(["a"]) && length(aws_cloudwatch_log_transformer.this[0].transformer_config[1].trim_string) == 0
    error_message = "The steps must keep their order, with one action each."
  }
}

run "transformer_parse_cloudfront" {
  command = plan

  variables {
    transformer = [{ parse_aws = "cloudfront" }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_cloudfront[0].source == "@message" && sum([for name in ["cloudfront", "postgres", "route53", "vpc", "waf"] : length(aws_cloudwatch_log_transformer.this[0].transformer_config[0]["parse_${name}"])]) == 1
    error_message = "Only this parser must be used."
  }
}

run "transformer_parse_postgres" {
  command = plan

  variables {
    transformer = [{ parse_aws = "postgres" }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_postgres[0].source == "@message" && sum([for name in ["cloudfront", "postgres", "route53", "vpc", "waf"] : length(aws_cloudwatch_log_transformer.this[0].transformer_config[0]["parse_${name}"])]) == 1
    error_message = "Only this parser must be used."
  }
}

run "transformer_parse_route53" {
  command = plan

  variables {
    transformer = [{ parse_aws = "route53" }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_route53[0].source == "@message" && sum([for name in ["cloudfront", "postgres", "route53", "vpc", "waf"] : length(aws_cloudwatch_log_transformer.this[0].transformer_config[0]["parse_${name}"])]) == 1
    error_message = "Only this parser must be used."
  }
}

run "transformer_parse_vpc" {
  command = plan

  variables {
    transformer = [{ parse_aws = "vpc" }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_vpc[0].source == "@message" && sum([for name in ["cloudfront", "postgres", "route53", "vpc", "waf"] : length(aws_cloudwatch_log_transformer.this[0].transformer_config[0]["parse_${name}"])]) == 1
    error_message = "Only this parser must be used."
  }
}

run "transformer_parse_waf" {
  command = plan

  variables {
    transformer = [{ parse_aws = "waf" }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_waf[0].source == "@message" && sum([for name in ["cloudfront", "postgres", "route53", "vpc", "waf"] : length(aws_cloudwatch_log_transformer.this[0].transformer_config[0]["parse_${name}"])]) == 1
    error_message = "Only this parser must be used."
  }
}

run "transformer_parse_ocsf" {
  command = plan

  variables {
    transformer = [{ parse_ocsf = "VPCFlow" }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_to_ocsf[0].event_source == "VPCFlow"
    error_message = "parse_ocsf must reach the transformer."
  }
}

run "transformer_parse_json" {
  command = plan

  variables {
    transformer = [{ parse_json = { source = "a", destination = "b" } }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_json[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_json[0].destination == "b"
    error_message = "parse_json must reach the transformer."
  }
}

run "transformer_parse_key_value" {
  command = plan

  variables {
    transformer = [{ parse_key_value = { source = "a", destination = "b", field_delimiter = ";", key_value_delimiter = ":", key_prefix = "p", non_match_value = "n", overwrite = true } }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].destination == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].field_delimiter == ";" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].key_value_delimiter == ":" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].key_prefix == "p" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].non_match_value == "n" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].overwrite_if_exists == true
    error_message = "parse_key_value must reach the transformer."
  }
}

run "transformer_csv" {
  command = plan

  variables {
    transformer = [{ csv = { source = "a", columns = ["x", "y"], delimiter = ";", quote_character = "q" } }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].csv[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].csv[0].columns == tolist(["x", "y"]) && aws_cloudwatch_log_transformer.this[0].transformer_config[0].csv[0].delimiter == ";" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].csv[0].quote_character == "q"
    error_message = "csv must reach the transformer."
  }
}

run "transformer_grok" {
  command = plan

  variables {
    transformer = [{ grok = { match = "%%{WORD:a}", source = "b" } }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[0].grok[0].match == "%%{WORD:a}" && aws_cloudwatch_log_transformer.this[0].transformer_config[0].grok[0].source == "b"
    error_message = "grok must reach the transformer."
  }
}

run "transformer_add_keys" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { add_keys = [{ key = "a", value = "b", overwrite = true }, { key = "c", value = "d" }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].add_keys[0].entry[0].key == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].add_keys[0].entry[0].value == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].add_keys[0].entry[0].overwrite_if_exists == true && aws_cloudwatch_log_transformer.this[0].transformer_config[1].add_keys[0].entry[1].overwrite_if_exists == false
    error_message = "add_keys must reach the transformer."
  }
}

run "transformer_copy_value" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { copy_value = [{ source = "a", target = "b", overwrite = true }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].copy_value[0].entry[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].copy_value[0].entry[0].target == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].copy_value[0].entry[0].overwrite_if_exists == true
    error_message = "copy_value must reach the transformer."
  }
}

run "transformer_move_keys" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { move_keys = [{ source = "a", target = "b", overwrite = true }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].move_keys[0].entry[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].move_keys[0].entry[0].target == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].move_keys[0].entry[0].overwrite_if_exists == true
    error_message = "move_keys must reach the transformer."
  }
}

run "transformer_rename_keys" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { rename_keys = [{ key = "a", rename_to = "b", overwrite = true }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].rename_keys[0].entry[0].key == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].rename_keys[0].entry[0].rename_to == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].rename_keys[0].entry[0].overwrite_if_exists == true
    error_message = "rename_keys must reach the transformer."
  }
}

run "transformer_split_string" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { split_string = [{ source = "a", delimiter = "," }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].split_string[0].entry[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].split_string[0].entry[0].delimiter == ","
    error_message = "split_string must reach the transformer."
  }
}

run "transformer_substitute_string" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { substitute_string = [{ source = "a", from = "b", to = "c" }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].substitute_string[0].entry[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].substitute_string[0].entry[0].from == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].substitute_string[0].entry[0].to == "c"
    error_message = "substitute_string must reach the transformer."
  }
}

run "transformer_type_converter" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { type_converter = [{ key = "a", type = "integer" }] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].type_converter[0].entry[0].key == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].type_converter[0].entry[0].type == "integer"
    error_message = "type_converter must reach the transformer."
  }
}

run "transformer_lower_case_string" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { lower_case_string = ["a"] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].lower_case_string[0].with_keys == tolist(["a"])
    error_message = "lower_case_string must reach the transformer."
  }
}

run "transformer_upper_case_string" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { upper_case_string = ["a"] }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].upper_case_string[0].with_keys == tolist(["a"])
    error_message = "upper_case_string must reach the transformer."
  }
}

run "transformer_date_time_converter" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { date_time_converter = { source = "a", target = "b", match_patterns = ["yyyy"], source_timezone = "UTC", target_timezone = "Asia/Tokyo", target_format = "yy", locale = "en" } }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].target == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].match_patterns == tolist(["yyyy"]) && aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].source_timezone == "UTC" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].target_timezone == "Asia/Tokyo" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].target_format == "yy" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].date_time_converter[0].locale == "en"
    error_message = "date_time_converter must reach the transformer."
  }
}

run "transformer_list_to_map" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { list_to_map = { source = "a", key = "b", value_key = "c", target = "d", flatten = true, flattened_element = "last" } }]
  }

  assert {
    condition     = aws_cloudwatch_log_transformer.this[0].transformer_config[1].list_to_map[0].source == "a" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].list_to_map[0].key == "b" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].list_to_map[0].value_key == "c" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].list_to_map[0].target == "d" && aws_cloudwatch_log_transformer.this[0].transformer_config[1].list_to_map[0].flatten == true && aws_cloudwatch_log_transformer.this[0].transformer_config[1].list_to_map[0].flattened_element == "last"
    error_message = "list_to_map must reach the transformer."
  }
}

run "transformer_defaults" {
  command = plan

  variables {
    transformer = [{ parse_key_value = {} }, { copy_value = [{ source = "a", target = "b" }] }, { move_keys = [{ source = "a", target = "b" }] }, { rename_keys = [{ key = "a", rename_to = "b" }] }, { list_to_map = { source = "a", key = "b" } }]
  }

  assert {
    condition     = !aws_cloudwatch_log_transformer.this[0].transformer_config[0].parse_key_value[0].overwrite_if_exists && !aws_cloudwatch_log_transformer.this[0].transformer_config[1].copy_value[0].entry[0].overwrite_if_exists && !aws_cloudwatch_log_transformer.this[0].transformer_config[2].move_keys[0].entry[0].overwrite_if_exists && !aws_cloudwatch_log_transformer.this[0].transformer_config[3].rename_keys[0].entry[0].overwrite_if_exists && !aws_cloudwatch_log_transformer.this[0].transformer_config[4].list_to_map[0].flatten
    error_message = "Nothing may be overwritten or flattened by default."
  }
}

run "transformer_null_step_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, null]
  }

  expect_failures = [var.transformer]
}

run "transformer_empty_step_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, {}]
  }

  expect_failures = [var.transformer]
}

run "transformer_two_actions_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { delete_keys = ["a"], trim_string = ["b"] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_no_parser_fails" {
  command = plan

  variables {
    transformer = [{ delete_keys = ["a"] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_bad_aws_fails" {
  command = plan

  variables {
    transformer = [{ parse_aws = "elb" }]
  }

  expect_failures = [var.transformer]
}

run "transformer_bad_ocsf_fails" {
  command = plan

  variables {
    transformer = [{ parse_ocsf = "Lambda" }]
  }

  expect_failures = [var.transformer]
}

run "transformer_six_keys_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { add_keys = [for i in range(6) : { key = "k${i}", value = "v" }] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_no_keys_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { add_keys = [] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_eleven_splits_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { split_string = [for i in range(11) : { source = "a", delimiter = "," }] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_bad_type_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { type_converter = [{ key = "a", type = "date" }] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_flatten_without_element_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { list_to_map = { source = "a", key = "b", flatten = true } }]
  }

  expect_failures = [var.transformer]
}

run "transformer_element_without_flatten_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { list_to_map = { source = "a", key = "b", flattened_element = "first" } }]
  }

  expect_failures = [var.transformer]
}

run "transformer_twice_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { add_keys = [{ key = "a", value = "b" }] }, { add_keys = [{ key = "c", value = "d" }] }]
  }

  expect_failures = [var.transformer]
}

run "transformer_parse_aws_second_fails" {
  command = plan

  variables {
    transformer = [{ parse_json = {} }, { parse_aws = "waf" }]
  }

  expect_failures = [var.transformer]
}

run "transformer_parse_ocsf_second_fails" {
  command = plan

  variables {
    transformer = [{ parse_aws = "vpc" }, { parse_ocsf = "VPCFlow" }]
  }

  expect_failures = [var.transformer]
}

run "transformer_too_many_fails" {
  command = plan

  variables {
    transformer = concat([{ parse_json = {} }], [for i in range(20) : { delete_keys = ["a"] }])
  }

  expect_failures = [var.transformer]
}

run "transformer_wrong_class_fails" {
  command = plan

  variables {
    log_group_class = "INFREQUENT_ACCESS"
    transformer     = [{ parse_json = {} }]
  }

  expect_failures = [var.transformer]
}

run "transformer_20_steps" {
  command = plan

  variables {
    transformer = concat([{ parse_json = {} }], [for i in range(19) : { delete_keys = ["a"] }])
  }

  assert {
    condition     = length(aws_cloudwatch_log_transformer.this[0].transformer_config) == 20
    error_message = "20 steps must be accepted."
  }
}

run "saved_queries" {
  command = plan

  variables {
    saved_queries = { errors = "fields @message | filter level = 'ERROR'" }
  }

  assert {
    condition     = aws_cloudwatch_query_definition.this["errors"].name == "orders-dev-api/errors" && aws_cloudwatch_query_definition.this["errors"].query_string == "fields @message | filter level = 'ERROR'" && aws_cloudwatch_query_definition.this["errors"].log_group_names == tolist(["/aws/lambda/orders-api"])
    error_message = "The query must be saved for this log group."
  }
}

run "saved_queries_empty_fails" {
  command = plan

  variables {
    saved_queries = { errors = " " }
  }

  expect_failures = [var.saved_queries]
}

run "saved_queries_long_fails" {
  command = plan

  variables {
    saved_queries = { errors = replace(format("%10001s", ""), " ", "q") }
  }

  expect_failures = [var.saved_queries]
}

run "saved_queries_at_limit" {
  command = plan

  variables {
    saved_queries = { errors = replace(format("%10000s", ""), " ", "q") }
  }

  assert {
    condition     = length(aws_cloudwatch_query_definition.this["errors"].query_string) == 10000
    error_message = "10,000 characters must be accepted."
  }
}

run "saved_queries_long_name_fails" {
  command = plan

  variables {
    saved_queries = { (replace(format("%191s", ""), " ", "q")) = "x" }
  }

  expect_failures = [var.saved_queries]
}

run "new_features_on" {
  state_key = "new"
  command   = apply

  variables {
    transformer   = [{ parse_json = {} }]
    saved_queries = { a = "x" }
  }

  assert {
    condition     = length(aws_cloudwatch_log_transformer.this) + length(aws_cloudwatch_query_definition.this) == 2
    error_message = "Both must exist."
  }
}

run "new_features_off" {
  state_key = "new"
  command   = apply

  assert {
    condition     = length(aws_cloudwatch_log_transformer.this) + length(aws_cloudwatch_query_definition.this) == 0 && aws_cloudwatch_log_group.this.name == "/aws/lambda/orders-api"
    error_message = "Both must go away, and the log group must stay."
  }
}

run "new_features_null" {
  command = plan

  variables {
    transformer   = null
    saved_queries = null
  }

  assert {
    condition     = length(aws_cloudwatch_log_transformer.this) + length(aws_cloudwatch_query_definition.this) == 0
    error_message = "Null must behave like not set."
  }
}

run "alarms_off" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }
  }

  assert {
    condition     = length(local.alarms) == 0 && length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }
}

run "alarms_on" {
  command = apply

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = keys(local.alarms) == ["anomalies", "archive_delivery_errors", "archive_delivery_throttling", "transformation_errors"]
    error_message = "Every alarm with a default must exist, and none that needs a threshold."
  }

  assert {
    condition     = length(output.alarm_arns) == 4
    error_message = "Outputs must have every alarm."
  }
}

run "alarms_with_thresholds" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { create = true, thresholds = { errors_count = 11, incoming_bytes = 12, incoming_events = 13, archive_forwarded_bytes = 14, emf_parsing_errors = 15, emf_validation_errors = 16 } }
  }

  assert {
    condition     = length(local.alarms) == 10
    error_message = "A threshold must turn on an alarm that needs one."
  }

  assert {
    condition     = [for key, alarm in local.alarms : key if length(alarm.metric_queries) > 0] == ["archive_delivery_errors", "archive_delivery_throttling", "archive_forwarded_bytes"]
    error_message = "AWS allows 200 alarms with a query, so only these four may use one."
  }

  assert {
    condition     = alltrue([for alarm in local.alarms : (alarm.statistic == "Sum") == (length(alarm.metric_queries) == 0)])
    error_message = "Every alarm without a query must add up its metric."
  }

  assert {
    condition     = local.alarms["errors_count"].threshold == 11
    error_message = "The threshold must be used."
  }

  assert {
    condition     = local.alarms["incoming_bytes"].threshold == 12
    error_message = "The threshold must be used."
  }

  assert {
    condition     = local.alarms["incoming_events"].threshold == 13
    error_message = "The threshold must be used."
  }
}

run "alarms_all_disabled" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { create = true, disabled = ["anomalies", "archive_delivery_errors", "archive_delivery_throttling", "archive_forwarded_bytes", "emf_parsing_errors", "emf_validation_errors", "errors_count", "incoming_bytes", "incoming_events", "transformation_errors"], thresholds = { archive_delivery_errors = 7 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "disabled must win, also over a threshold."
  }
}

run "alarms_one_disabled" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { create = true, disabled = ["archive_delivery_errors"] }
  }

  assert {
    condition     = !contains(keys(local.alarms), "archive_delivery_errors") && length(local.alarms) == 3
    error_message = "Only this alarm may go."
  }
}

run "alarms_threshold_changed" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { create = true, thresholds = { archive_delivery_errors = 42 } }
  }

  assert {
    condition     = local.alarms["archive_delivery_errors"].threshold == 42 && endswith(local.alarms["archive_delivery_errors"].description, "Threshold: 42.")
    error_message = "Alarm and description must have the new threshold."
  }
}

run "alarms_bad_topic" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { disabled = ["nope"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { thresholds = { nope = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero_threshold" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { thresholds = { archive_delivery_errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_values" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { create = true, thresholds = { errors_count = 10, incoming_bytes = 1000, incoming_events = 5 } }
  }

  assert {
    condition     = local.alarms["archive_delivery_errors"].metric_queries.q1.expression == "SELECT SUM(DeliveryErrors) FROM \"AWS/Logs\" WHERE LogGroupName = '/aws/lambda/orders-api' AND FilterName = 'orders-dev-api-archive'" && local.alarms["archive_delivery_throttling"].metric_queries.q1.expression == "SELECT SUM(DeliveryThrottling) FROM \"AWS/Logs\" WHERE LogGroupName = '/aws/lambda/orders-api' AND FilterName = 'orders-dev-api-archive'"
    error_message = "Delivery alarms must watch only this subscription."
  }

  assert {
    condition     = local.alarms["errors_count"].namespace == "Orders/Api" && local.alarms["errors_count"].metric_name == "Error Count" && length(local.alarms["errors_count"].dimensions) == 0 && local.alarms["errors_count"].period == 300
    error_message = "The alarm must read the metric of the filter."
  }

  assert {
    condition     = local.alarms["transformation_errors"].metric_name == "TransformationErrors" && local.alarms["transformation_errors"].dimensions == { LogGroupName = "/aws/lambda/orders-api" } && local.alarms["transformation_errors"].statistic == "Sum" && alltrue([for key, metric in { incoming_bytes = "IncomingBytes", incoming_events = "IncomingLogEvents" } : local.alarms[key].namespace == "AWS/Logs" && local.alarms[key].metric_name == metric && local.alarms[key].dimensions == { LogGroupName = "/aws/lambda/orders-api" } && local.alarms[key].period == 3600])
    error_message = "The alarms must watch only this log group."
  }

  assert {
    condition     = local.alarms["anomalies"].namespace == "AWS/Logs" && local.alarms["anomalies"].metric_name == "AnomalyCount" && local.alarms["anomalies"].dimensions == { LogAnomalyDetector = "orders-dev-api-anomaly", LogAnomalyPriority = "HIGH" }
    error_message = "The alarm must watch only this detector."
  }

  assert {
    condition     = local.alarms["incoming_events"].comparison_operator == "LessThanThreshold" && local.alarms["incoming_events"].treat_missing_data == "breaching" && alltrue([for key, alarm in local.alarms : alarm.comparison_operator == "GreaterThanOrEqualToThreshold" && alarm.treat_missing_data == "notBreaching" if key != "incoming_events"])
    error_message = "A silent log group must alarm only for incoming_events."
  }

  assert {
    condition     = alltrue([for key in ["archive_delivery_errors", "archive_delivery_throttling", "transformation_errors", "anomalies"] : local.alarms[key].threshold == 1])
    error_message = "One error must be enough."
  }
}

run "alarms_filter_with_dimensions" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    transformer          = [{ parse_json = {} }]
    anomaly_detector     = { create = true }
    metric_filters = {
      errors = { pattern = "ERROR", metric_name = "Error Count", metric_namespace = "Orders/Api", metric_value = "1" }
      routes = { pattern = "{ $.route = * }", metric_name = "Routes", metric_namespace = "Orders/Api", metric_value = "1", dimensions = { Route = "$.route" } }
    }

    alarms = { thresholds = { routes_count = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_plain_log_group" {
  command = plan

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "A plain log group has no alarm without a threshold."
  }
}

run "alarms_formats_and_volume" {
  command = plan

  variables {
    subscription_filters = { archive = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:logs", function = true } }
    alarms               = { create = true, thresholds = { archive_forwarded_bytes = 14, emf_parsing_errors = 1, emf_validation_errors = 1 } }
  }

  assert {
    condition     = strcontains(local.alarms["archive_forwarded_bytes"].metric_queries.q1.expression, "SUM(ForwardedBytes) FROM \"AWS/Logs\"") && strcontains(local.alarms["archive_forwarded_bytes"].metric_queries.q1.expression, "-archive'") && local.alarms["archive_forwarded_bytes"].metric_queries.q1.period == 3600
    error_message = "Only this subscription may be counted, each hour."
  }

  assert {
    condition     = alltrue([for key, metric in { emf_parsing_errors = "EMFParsingErrors", emf_validation_errors = "EMFValidationErrors" } : local.alarms[key].metric_name == metric && local.alarms[key].dimensions == { LogGroupName = var.log_group_name }])
    error_message = "Only this log group may be counted."
  }
}

run "metric_filter_own_namespace" {
  command = plan

  variables {
    metric_filters = { errors = { pattern = "ERROR", metric_name = "Errors", metric_value = "1" } }
    alarms         = { create = true, thresholds = { errors_count = 1 } }
  }

  assert {
    condition     = aws_cloudwatch_log_metric_filter.this["errors"].metric_transformation[0].namespace == local.rendered_name && local.alarms["errors_count"].namespace == local.rendered_name
    error_message = "Each log group must have its own metric by default."
  }
}

run "a_function_lets_cloudwatch_call_it" {
  command = plan

  variables {
    subscription_filters = {
      ours   = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper:live", function = true }
      theirs = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:other", function = false }
    }
  }

  assert {
    condition     = keys(aws_lambda_permission.this) == ["ours"] && aws_lambda_permission.this["ours"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:log-shipper" && aws_lambda_permission.this["ours"].qualifier == "live" && startswith(aws_lambda_permission.this["ours"].principal, "logs.")
    error_message = "CloudWatch Logs needs a right on the version that it calls, or AWS refuses the subscription."
  }
}

run "a_function_needs_an_answer" {
  command = plan

  variables {
    subscription_filters = { lambda = { destination_arn = "arn:aws:lambda:us-east-1:111122223333:function:log-shipper" } }
  }

  expect_failures = [aws_cloudwatch_log_subscription_filter.this]
}

run "scheduled_queries_off_by_default" {
  command = plan

  assert {
    condition     = length(aws_cloudcontrolapi_resource.scheduled_query) + length(module.query_role) + length(module.query_delivery_role) + length(terraform_data.region) == 0 && length(output.scheduled_query_arns) == 0
    error_message = "Without scheduled_queries there must be no query and no role."
  }
}

run "scheduled_query_defaults" {
  command   = apply
  state_key = "scheduled"

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 1440 } }
  }

  assert {
    condition = aws_cloudcontrolapi_resource.scheduled_query["daily"].type_name == "AWS::Logs::ScheduledQuery" && aws_cloudcontrolapi_resource.scheduled_query["daily"].desired_state == jsonencode({
      Name                = "orders-dev-api-daily"
      Description         = ""
      QueryLanguage       = "CWLI"
      QueryString         = "stats count(*)"
      LogGroupIdentifiers = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api"]
      ScheduleExpression  = "cron(0 7 * * ? *)"
      Timezone            = "UTC"
      StartTimeOffset     = 86400
      ExecutionRoleArn    = "arn:aws:iam::111122223333:role/mock"
      State               = "ENABLED"
      Tags = [
        { Key = "Application", Value = "orders" },
        { Key = "Environment", Value = "dev" },
        { Key = "ManagedBy", Value = "Terraform" },
        { Key = "Name", Value = "orders-dev-api-daily" },
      ]
    })
    error_message = "The query must have exactly these settings, and no target."
  }

  assert {
    condition     = module.query_role[0].name == "orders-dev-api-log-group-query-us-east-1" && length(module.query_delivery_role) == 0
    error_message = "One role that searches, and none for S3."
  }

  assert {
    condition = jsonencode(local.query_statements) == jsonencode([
      { Sid = "SearchLogs", Effect = "Allow", Action = ["logs:StartQuery", "logs:GetQueryResults"], Resource = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api", "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api:*"] },
      { Sid = "ActionsWithoutResource", Effect = "Allow", Action = ["logs:StopQuery", "logs:DescribeLogGroups"], Resource = "*" },
      { Sid = "ReadEncryptedLogs", Effect = "Allow", Action = ["kms:Decrypt", "kms:DescribeKey"], Resource = [var.kms_key_arn] },
    ])
    error_message = "The role may search only this log group, with its key."
  }

  assert {
    condition     = output.scheduled_query_arns["daily"] == "arn:aws:logs:us-east-1:111122223333:scheduled-query:00000000-0000-0000-0000-000000000000"
    error_message = "The output must have the ARN."
  }
}

run "scheduled_queries_off_again" {
  command   = apply
  state_key = "scheduled"

  variables {
    scheduled_queries = null
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.scheduled_query) + length(module.query_role) == 0 && aws_cloudwatch_log_group.this.name == "/aws/lambda/orders-api"
    error_message = "The query and its role must go, and the log group must stay."
  }
}

run "scheduled_query_every_field" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    scheduled_queries = {
      weekly = {
        description         = "Errors of the week."
        query               = "fields @message"
        language            = "PPL"
        schedule            = "cron(0 7 ? * MON *)"
        timezone            = "Europe/Berlin"
        window_minutes      = 10080
        enabled             = false
        more_log_group_arns = ["arn:aws:logs:us-east-1:111122223333:log-group:web"]
        more_kms_key_arns   = ["arn:aws:kms:us-east-1:111122223333:key/web"]
        s3                  = { bucket_arn = "arn:aws:s3:::orders-reports", path = "logs/errors/", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/bucket" }
      }
      sql = { query = "SELECT count(*) FROM `/aws/lambda/orders-api`", language = "SQL", schedule = "cron(0 8 * * ? *)", window_minutes = 1, s3 = { bucket_arn = "arn:aws:s3:::orders-plain" } }
    }
    scheduled_query_roles = {
      query_policy_arns        = ["arn:aws:iam::111122223333:policy/unmask"]
      delivery_policy_arns     = ["arn:aws:iam::111122223333:policy/more"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }
  }

  assert {
    condition = alltrue([
      for state in [jsondecode(aws_cloudcontrolapi_resource.scheduled_query["weekly"].desired_state)] : alltrue([
        state.Description == "Errors of the week.", state.QueryLanguage == "PPL", state.Timezone == "Europe/Berlin", state.StartTimeOffset == 604800, state.State == "DISABLED",
        state.LogGroupIdentifiers == ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-api", "arn:aws:logs:us-east-1:111122223333:log-group:web"],
        state.DestinationConfiguration == { S3Configuration = { DestinationIdentifier = "s3://orders-reports/logs/errors/", RoleArn = "arn:aws:iam::111122223333:role/mock" } },
      ])
    ])
    error_message = "Every field must reach the query."
  }

  assert {
    condition     = !contains(keys(jsondecode(aws_cloudcontrolapi_resource.scheduled_query["sql"].desired_state)), "LogGroupIdentifiers") && jsondecode(aws_cloudcontrolapi_resource.scheduled_query["sql"].desired_state).DestinationConfiguration.S3Configuration.DestinationIdentifier == "s3://orders-plain/"
    error_message = "SQL names its log groups in the query."
  }

  assert {
    condition     = jsonencode(local.query_statements[2]) == jsonencode({ Sid = "ReadEncryptedLogs", Effect = "Allow", Action = ["kms:Decrypt", "kms:DescribeKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/web"] }) && contains(local.query_statements[0].Resource, "arn:aws:logs:us-east-1:111122223333:log-group:web:*")
    error_message = "The role must reach the other log group and its key."
  }

  assert {
    condition = jsonencode(local.query_delivery_statements) == jsonencode([
      { Sid = "WriteResults", Effect = "Allow", Action = ["s3:PutObject"], Resource = ["arn:aws:s3:::orders-plain/*", "arn:aws:s3:::orders-reports/logs/errors/*"], Condition = { StringEquals = { "aws:ResourceAccount" = "111122223333" } } },
      { Effect = "Allow", Action = ["kms:GenerateDataKey"], Resource = "arn:aws:kms:us-east-1:111122223333:key/bucket", Condition = { StringEquals = { "kms:ViaService" = "s3.us-east-1.amazonaws.com" }, StringLike = { "kms:EncryptionContext:aws:s3:arn" = "arn:aws:s3:::orders-reports*" } } },
    ])
    error_message = "The second role may only write below the paths, with the key of the bucket."
  }
}

run "scheduled_query_own_roles" {
  command = apply

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 1440, s3 = { bucket_arn = "arn:aws:s3:::orders-reports" } } }
    scheduled_query_roles = {
      query_role    = { arn = "arn:aws:iam::111122223333:role/own-query" }
      delivery_role = { arn = "arn:aws:iam::111122223333:role/own-delivery" }
    }
  }

  assert {
    condition     = length(module.query_role) + length(module.query_delivery_role) == 0 && jsondecode(aws_cloudcontrolapi_resource.scheduled_query["daily"].desired_state).ExecutionRoleArn == "arn:aws:iam::111122223333:role/own-query" && jsondecode(aws_cloudcontrolapi_resource.scheduled_query["daily"].desired_state).DestinationConfiguration.S3Configuration.RoleArn == "arn:aws:iam::111122223333:role/own-delivery"
    error_message = "With own roles the module must make none."
  }
}

run "scheduled_query_limits" {
  command = plan

  variables {
    log_group_class   = "INFREQUENT_ACCESS"
    scheduled_queries = { most = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 1440, more_log_group_arns = [for i in range(49) : "arn:aws:logs:us-east-1:111122223333:log-group:g${i}"], description = join("", [for i in range(1024) : "d"]) } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.scheduled_query) == 1
    error_message = "50 log groups and the class INFREQUENT_ACCESS must work."
  }
}

run "scheduled_query_key_fails" {
  command = plan

  variables {
    scheduled_queries = { Daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_null_entry_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = null }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_empty_query_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = " ", schedule = "cron(0 7 * * ? *)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_long_query_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = join("", [for i in range(1001) : "0123456789"]), schedule = "cron(0 7 * * ? *)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_long_description_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, description = "${join("", [for i in range(1024) : "d"])}d" } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_language_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, language = "KQL" } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_rate_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "rate(5 minutes)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_cron_five_fields_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ?)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_timezone_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, timezone = "" } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_window_zero_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 0 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_too_many_groups_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, more_log_group_arns = [for i in range(50) : "arn:aws:logs:us-east-1:111122223333:log-group:g${i}"] } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_group_with_star_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, more_log_group_arns = ["arn:aws:logs:us-east-1:111122223333:log-group:g:*"] } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_key_alias_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, more_kms_key_arns = ["alias/logs"] } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_bucket_name_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, s3 = { bucket_arn = "orders-reports" } } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_path_without_slash_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, s3 = { bucket_arn = "arn:aws:s3:::orders-reports", path = "logs" } } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_bucket_key_fails" {
  command = plan

  variables {
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60, s3 = { bucket_arn = "arn:aws:s3:::orders-reports", kms_key_arn = "alias/x" } } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_delivery_class_fails" {
  command = plan

  variables {
    log_group_class   = "DELIVERY"
    scheduled_queries = { daily = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_long_name_fails" {
  command = plan

  variables {
    name              = join("", [for i in range(230) : "n"])
    scheduled_queries = { daily_report_of_errors = { query = "stats count(*)", schedule = "cron(0 7 * * ? *)", window_minutes = 60 } }
  }

  expect_failures = [var.scheduled_queries]
}

run "scheduled_query_roles_role_arn_fails" {
  command = plan

  variables {
    scheduled_query_roles = { delivery_role = { arn = "own" } }
  }

  expect_failures = [var.scheduled_query_roles]
}

run "scheduled_query_roles_query_policy_with_own_role_fails" {
  command = plan

  variables {
    scheduled_query_roles = { query_role = { arn = "arn:aws:iam::111122223333:role/own" }, query_policy_arns = ["arn:aws:iam::111122223333:policy/x"] }
  }

  expect_failures = [var.scheduled_query_roles]
}

run "scheduled_query_roles_delivery_policy_with_own_role_fails" {
  command = plan

  variables {
    scheduled_query_roles = { delivery_role = { arn = "arn:aws:iam::111122223333:role/own" }, delivery_policy_arns = ["arn:aws:iam::111122223333:policy/x"] }
  }

  expect_failures = [var.scheduled_query_roles]
}

run "scheduled_query_roles_policy_arn_fails" {
  command = plan

  variables {
    scheduled_query_roles = { query_policy_arns = ["x"] }
  }

  expect_failures = [var.scheduled_query_roles]
}
