mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-source:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery" {
    defaults = { id = "mocked", arn = "arn:aws:logs:us-east-1:111122223333:delivery:mocked" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_stream" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:metric-stream/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "web"
}

run "defaults_create_nothing" {
  command = plan

  assert {
    condition     = length(aws_cloudwatch_log_delivery_source.this) + length(aws_cloudwatch_log_delivery_destination.this) + length(aws_cloudwatch_log_delivery.this) + length(aws_cloudwatch_metric_stream.this) + length(module.role) + length(module.alarms.alarm_arns) == 0
    error_message = "Without optional inputs nothing may be created."
  }
}

run "everything" {
  command = plan

  variables {
    tags = { Team = "web" }

    log_sources = {
      cdn = {
        resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7"
        log_type     = "ACCESS_LOGS"
      }
      kb-traces = {
        resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"
        log_type     = "TRACES"
      }
    }

    log_destinations = {
      search  = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/cdn", output_format = "json" }
      archive = { arn = "arn:aws:s3:::shop-prod-logs/cdn", output_format = "parquet" }
      stream  = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-logs", output_format = "w3c" }
      traces  = { xray = true }
    }

    log_deliveries = {
      cdn-search = {
        source        = "cdn"
        destination   = "search"
        record_fields = ["date", "time", "c-ip", "cs-method", "cs-uri-stem", "sc-status"]
      }
      cdn-archive = {
        source      = "cdn"
        destination = "archive"
        s3          = { suffix_path = "{DistributionId}/{yyyy}/{MM}/{dd}", hive_compatible_path = true }
      }
      cdn-stream = {
        source          = "cdn"
        destination     = "stream"
        field_delimiter = "\t"
      }
      kb-traces = { source = "kb-traces", destination = "traces" }
    }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_source.this["cdn"].name == "shop-dev-web-cdn" && aws_cloudwatch_log_delivery_source.this["cdn"].log_type == "ACCESS_LOGS" && aws_cloudwatch_log_delivery_source.this["cdn"].resource_arn == var.log_sources["cdn"].resource_arn
    error_message = "A source must name its resource and log type."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_destination.this["search"].name == "shop-dev-web-search" && aws_cloudwatch_log_delivery_destination.this["search"].output_format == "json" && aws_cloudwatch_log_delivery_destination.this["search"].delivery_destination_configuration[0].destination_resource_arn == var.log_destinations["search"].arn
    error_message = "A destination must name its target and format."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_destination.this["traces"].delivery_destination_type == "XRAY" && length(aws_cloudwatch_log_delivery_destination.this["traces"].delivery_destination_configuration) == 0 && aws_cloudwatch_log_delivery_destination.this["traces"].output_format == null
    error_message = "X-Ray must have a type and no ARN."
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery.this) == 4
    error_message = "Each entry must make a delivery."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.this["cdn-search"].record_fields == tolist(["date", "time", "c-ip", "cs-method", "cs-uri-stem", "sc-status"])
    error_message = "Fields must keep their order."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.this["cdn-stream"].field_delimiter == "\t"
    error_message = "The delimiter must be passed."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.this["cdn-archive"].s3_delivery_configuration[0].suffix_path == "{DistributionId}/{yyyy}/{MM}/{dd}" && aws_cloudwatch_log_delivery.this["cdn-archive"].s3_delivery_configuration[0].enable_hive_compatible_path
    error_message = "The S3 path must be passed."
  }

  assert {
    condition     = alltrue([for tags in [aws_cloudwatch_log_delivery_source.this["cdn"].tags, aws_cloudwatch_log_delivery_destination.this["search"].tags, aws_cloudwatch_log_delivery.this["cdn-search"].tags] : tags["Team"] == "web" && tags["Name"] == "shop-dev-web" && tags["Application"] == "shop" && tags["Environment"] == "dev" && tags["ManagedBy"] == "Terraform"])
    error_message = "Everything must be tagged."
  }
}

run "applied" {
  command = apply

  variables {
    tags = { Team = "web" }

    log_sources = {
      cdn = {
        resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7"
        log_type     = "ACCESS_LOGS"
      }
      kb-traces = {
        resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678"
        log_type     = "TRACES"
      }
    }

    log_destinations = {
      search  = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/cdn", output_format = "json" }
      archive = { arn = "arn:aws:s3:::shop-prod-logs/cdn", output_format = "parquet" }
      stream  = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-logs", output_format = "w3c" }
      traces  = { xray = true }
    }

    log_deliveries = {
      cdn-search = {
        source        = "cdn"
        destination   = "search"
        record_fields = ["date", "time", "c-ip", "cs-method", "cs-uri-stem", "sc-status"]
      }
      cdn-archive = {
        source      = "cdn"
        destination = "archive"
        s3          = { suffix_path = "{DistributionId}/{yyyy}/{MM}/{dd}", hive_compatible_path = true }
      }
      cdn-stream = {
        source          = "cdn"
        destination     = "stream"
        field_delimiter = "\t"
      }
      kb-traces = { source = "kb-traces", destination = "traces" }
    }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.this["cdn-search"].delivery_destination_arn == output.log_destination_arns["search"]
    error_message = "Each delivery must write to its destination."
  }

  assert {
    condition     = length(output.log_source_arns) == 2 && output.log_source_names["cdn"] == "shop-dev-web-cdn" && output.log_delivery_ids["cdn-search"] == "mocked" && output.log_delivery_arns["cdn-search"] == "arn:aws:logs:us-east-1:111122223333:delivery:mocked" && output.log_source_arns["cdn"] == "arn:aws:logs:us-east-1:111122223333:delivery-source:mocked"
    error_message = "Outputs must describe what exists."
  }
}

run "new_source_makes_new_delivery" {
  state_key = "new_source"
  command   = apply

  variables {
    log_sources = {
      cdn = { resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7", log_type = "ACCESS_LOGS" }
      kb  = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/KB12345678", log_type = "APPLICATION_LOGS" }
    }
    log_destinations = { search = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/cdn" } }
    log_deliveries = {
      one = { source = "cdn", destination = "search" }
      two = { source = "kb", destination = "search" }
    }
  }

  override_resource {
    target = aws_cloudwatch_log_delivery_source.this["cdn"]
    values = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-source:from-the-arn" }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.this["one"].delivery_source_name == "from-the-arn" && aws_cloudwatch_log_delivery.this["two"].delivery_source_name == "mocked"
    error_message = "The name must come from the ARN, which is new when AWS makes a new source, or AWS refuses to delete the old one."
  }
}

run "wildcard_sources" {
  command = plan

  variables {
    log_sources = {
      findings = { resource_arn = "arn:aws:securityhub:us-east-1:111122223333:hubv2/*", log_type = "SECURITY_FINDING_LOGS" }
      queries  = { resource_arn = "arn:aws:logs:us-east-1:111122223333:log-group:*", log_type = "INSIGHTS_QUERY_LOGS" }
      bucket   = { resource_arn = "arn:aws:s3:::shop-files", log_type = "S3_SERVER_ACCESS_LOGS" }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery_source.this) == 3
    error_message = "Wildcard ARNs and ARNs without an account must be accepted."
  }
}

run "path_defaults" {
  command = plan

  variables {
    log_sources      = { a = { resource_arn = "arn:aws:s3:::shop-files", log_type = "S3_SERVER_ACCESS_LOGS" } }
    log_destinations = { b = { arn = "arn:aws:s3:::shop-logs" } }
    log_deliveries   = { c = { source = "a", destination = "b", s3 = { suffix_path = "x" } } }
  }

  assert {
    condition     = !aws_cloudwatch_log_delivery.this["c"].s3_delivery_configuration[0].enable_hive_compatible_path
    error_message = "Hive paths must be off by default."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_destination.this["b"].output_format == null
    error_message = "AWS must choose the format by default."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "a.b"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    name = join("", [for i in range(230) : "a"])
  }

  expect_failures = [var.name]
}

run "rejects_aws_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "1" }
  }

  expect_failures = [var.tags]
}

run "rejects_many_tags" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_source_label" {
  command = plan

  variables {
    log_sources = { "a.b" = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_long_source_label" {
  command = plan

  variables {
    log_sources = { "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_source_arn" {
  command = plan

  variables {
    log_sources = { "a" = { resource_arn = "bucket", log_type = "TRACES" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_log_type" {
  command = plan

  variables {
    log_sources = { "a" = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "access-logs" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_single_hub" {
  command = plan

  variables {
    log_sources = { "a" = { resource_arn = "arn:aws:securityhub:us-east-1:111122223333:hub/default", log_type = "SECURITY_FINDING_LOGS" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_single_log_group" {
  command = plan

  variables {
    log_sources = { "a" = { resource_arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", log_type = "INSIGHTS_QUERY_LOGS" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_source_of_other_account" {
  command = plan

  variables {
    log_sources = { "a" = { resource_arn = "arn:aws:bedrock:us-east-1:444455556666:knowledge-base/A", log_type = "TRACES" } }
  }

  expect_failures = [aws_cloudwatch_log_delivery_source.this]
}

run "rejects_source_twice" {
  command = plan

  variables {
    log_sources = { for key in ["a", "b"] : key => { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
  }

  expect_failures = [var.log_sources]
}

run "rejects_null_source" {
  command = plan

  variables {
    log_sources = { a = null }
  }

  expect_failures = [var.log_sources]
}

run "rejects_cloudfront_in_other_region" {
  command = plan

  variables {
    log_sources = { a = { resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1", log_type = "ACCESS_LOGS" } }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  expect_failures = [aws_cloudwatch_log_delivery_source.this]
}

run "rejects_destination_label" {
  command = plan

  variables {
    log_destinations = { "a.b" = { xray = true } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_empty_destination" {
  command = plan

  variables {
    log_destinations = { "a" = {} }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_xray_with_arn" {
  command = plan

  variables {
    log_destinations = { "a" = { xray = true, arn = "arn:aws:s3:::shop-logs" } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_queue_destination" {
  command = plan

  variables {
    log_destinations = { "a" = { arn = "arn:aws:sqs:us-east-1:111122223333:a" } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_output_format" {
  command = plan

  variables {
    log_destinations = { "a" = { arn = "arn:aws:s3:::shop-logs", output_format = "csv" } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_parquet_for_log_group" {
  command = plan

  variables {
    log_destinations = { "a" = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/cdn", output_format = "parquet" } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_parquet_for_firehose" {
  command = plan

  variables {
    log_destinations = { "a" = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-logs", output_format = "parquet" } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_xray_format" {
  command = plan

  variables {
    log_destinations = { "a" = { xray = true, output_format = "json" } }
  }

  expect_failures = [var.log_destinations]
}

run "rejects_destination_of_other_account" {
  command = plan

  variables {
    log_destinations = { "a" = { arn = "arn:aws:logs:us-east-1:444455556666:log-group:a" } }
  }

  expect_failures = [aws_cloudwatch_log_delivery_destination.this]
}

run "rejects_unknown_source" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "x", destination = "b" } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_unknown_destination" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "x" } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_delivery_twice" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "b" }, c = { source = "s", destination = "b" } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_many_fields" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "b", record_fields = [for i in range(129) : "f${i}"] } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_empty_field" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "b", record_fields = [""] } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_delimiter_with_json" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "b", field_delimiter = "," } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_long_delimiter" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "g", field_delimiter = "123456" } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_s3_options_for_log_group" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "g", s3 = {} } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_empty_suffix" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "b", s3 = { suffix_path = "" } } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_long_suffix" {
  command = plan

  variables {
    log_sources = { s = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/A", log_type = "TRACES" } }
    log_destinations = {
      b = { arn = "arn:aws:s3:::shop-logs", output_format = "json" }
      g = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:a", output_format = "plain" }
    }
    log_deliveries = { a = { source = "s", destination = "b", s3 = { suffix_path = join("", [for i in range(257) : "a"]) } } }
  }

  expect_failures = [var.log_deliveries]
}

run "stream_defaults" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].name == "shop-dev-web-main" && aws_cloudwatch_metric_stream.this["main"].firehose_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics" && aws_cloudwatch_metric_stream.this["main"].output_format == "json" && aws_cloudwatch_metric_stream.this["main"].include_linked_accounts_metrics == false
    error_message = "Name, target and defaults must be right."
  }

  assert {
    condition     = one(aws_cloudwatch_metric_stream.this["main"].include_filter).namespace == "AWS/SQS" && length(coalesce(one(aws_cloudwatch_metric_stream.this["main"].include_filter).metric_names, [])) == 0
    error_message = "An empty list means the whole namespace."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].exclude_filter) == 0 && length(aws_cloudwatch_metric_stream.this["main"].statistics_configuration) == 0
    error_message = "No other filter or statistic by default."
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].tags["Application"] == "shop" && aws_cloudwatch_metric_stream.this["main"].tags["Environment"] == "dev" && aws_cloudwatch_metric_stream.this["main"].tags["Name"] == "shop-dev-web-main" && aws_cloudwatch_metric_stream.this["main"].tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags must be set."
  }
}

run "stream_outputs" {
  command = apply

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = output.metric_stream_role_arns["main"] == "arn:aws:iam::111122223333:role/mocked" && aws_cloudwatch_metric_stream.this["main"].role_arn == output.metric_stream_role_arns["main"]
    error_message = "The stream must use the role of the module."
  }

  assert {
    condition     = output.metric_stream_arns["main"] == "arn:aws:cloudwatch:us-east-1:111122223333:metric-stream/mocked" && output.metric_stream_names["main"] == "shop-dev-web-main" && length(output.alarm_arns) == 0
    error_message = "Every output must be set, and no alarm exists by default."
  }
}

run "stream_include" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/EC2" = ["CPUUtilization", "NetworkIn"], "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = { for filter in aws_cloudwatch_metric_stream.this["main"].include_filter : filter.namespace => length(coalesce(filter.metric_names, [])) } == { "AWS/EC2" = 2, "AWS/SQS" = 0 }
    error_message = "Each namespace is one filter."
  }
}

run "stream_exclude" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { "AWS/EC2" = ["CPUUtilization"] }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].include_filter) == 0 && one(aws_cloudwatch_metric_stream.this["main"].exclude_filter).namespace == "AWS/EC2" && one(one(aws_cloudwatch_metric_stream.this["main"].exclude_filter).metric_names) == "CPUUtilization"
    error_message = "Only the exclude filter is set."
  }
}

run "stream_all_metrics" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        all_metrics  = true
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].include_filter) == 0 && length(aws_cloudwatch_metric_stream.this["main"].exclude_filter) == 0
    error_message = "No filter means every metric."
  }
}

run "stream_format_opentelemetry1_0" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        output_format         = "opentelemetry1.0"
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A"], statistics = ["p99", "p99.9"] }]
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].output_format == "opentelemetry1.0"
    error_message = "The format must reach the stream."
  }
}

run "stream_format_opentelemetry0_7" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        output_format         = "opentelemetry0.7"
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A"], statistics = ["p99", "p99.9"] }]
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].output_format == "opentelemetry0.7"
    error_message = "The format must reach the stream."
  }
}

run "stream_additional_statistics" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A", "B"], statistics = ["p99", "tm90"] }]
      }
    }
  }

  assert {
    condition     = one(aws_cloudwatch_metric_stream.this["main"].statistics_configuration).additional_statistics == toset(["p99", "tm90"]) && toset([for metric in one(aws_cloudwatch_metric_stream.this["main"].statistics_configuration).include_metric : "${metric.namespace} ${metric.metric_name}"]) == toset(["AWS/SQS A", "AWS/SQS B"])
    error_message = "Every metric of an entry gets its statistics."
  }
}

run "stream_statistics_with_all_metrics" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = {}
        all_metrics           = true
        additional_statistics = [{ namespace = "Any", metric_names = ["A"], statistics = ["p50"] }]
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].statistics_configuration) == 1
    error_message = "Without include every metric can have statistics."
  }
}

run "stream_statistics_of_named_metric" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = ["A", "B"] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A"], statistics = ["p50"] }]
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].statistics_configuration) == 1
    error_message = "A metric that include sends can have statistics."
  }
}

run "stream_linked_accounts" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn            = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include                 = { "AWS/SQS" = [] }
        include_linked_accounts = true
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].include_linked_accounts_metrics
    error_message = "include_linked_accounts must reach the stream."
  }
}

run "stream_tags" {
  command = plan

  variables {
    tags = { Team = "a", Name = "x", ManagedBy = "x" }

    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].tags["Team"] == "a" && aws_cloudwatch_metric_stream.this["main"].tags["Name"] == "shop-dev-web-main" && aws_cloudwatch_metric_stream.this["main"].tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags must win."
  }
}

run "stream_nulls" {
  command = plan

  variables {
    tags = null

    metric_streams = {
      main = {
        firehose_arn             = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include                  = { "AWS/SQS" = [] }
        exclude                  = null
        all_metrics              = null
        output_format            = null
        additional_statistics    = null
        include_linked_accounts  = null
        firehose_kms_key_arn     = null
        permissions_boundary_arn = null
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_stream.this["main"].output_format == "json" && length(aws_cloudwatch_metric_stream.this["main"].exclude_filter) == 0 && !aws_cloudwatch_metric_stream.this["main"].include_linked_accounts_metrics
    error_message = "null must behave as not set."
  }
}

run "stream_policy_default" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = jsonencode(local.stream_statements["main"]) == jsonencode({ PutRecords = { actions = ["firehose:PutRecord", "firehose:PutRecordBatch"], resources = ["arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"] } })
    error_message = "The role may only write to this Firehose stream."
  }
}

run "stream_policy_with_key" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn         = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include              = { "AWS/SQS" = [] }
        firehose_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      }
    }
  }

  assert {
    condition     = jsonencode(local.stream_statements["main"]["UseFirehoseKey"]) == jsonencode({ actions = ["kms:Decrypt", "kms:GenerateDataKey"], conditions = [{ test = "StringEquals", values = ["firehose.us-east-1.amazonaws.com"], variable = "kms:ViaService" }], resources = ["arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"] })
    error_message = "The key may be used only through Firehose."
  }

  assert {
    condition     = length(local.stream_statements["main"]) == 2
    error_message = "The write statement must stay."
  }
}

run "stream_alarm_values" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }

    alarms = { create = true, thresholds = { main_publish_errors = 0.05 } }
  }

  assert {
    condition     = local.alarms["main_publish_errors"].threshold == 0.05 && local.alarms["main_publish_errors"].metric_name == "PublishErrorRate" && local.alarms["main_publish_errors"].namespace == "AWS/CloudWatch/MetricStreams" && local.alarms["main_publish_errors"].statistic == "Average" && local.alarms["main_publish_errors"].comparison_operator == "GreaterThanThreshold" && local.alarms["main_publish_errors"].treat_missing_data == "notBreaching" && local.alarms["main_publish_errors"].dimensions.MetricStreamName == "shop-dev-web-main"
    error_message = "The alarm must watch this stream."
  }
}

run "stream_alarm_on" {
  state_key = "onoff"
  command   = apply

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }

    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:t" }
  }

  assert {
    condition     = output.alarm_arns == tomap({ main_publish_errors = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" })
    error_message = "The alarm must exist."
  }
}

run "stream_alarm_off" {
  state_key = "onoff"
  command   = apply

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && output.metric_stream_names["main"] == "shop-dev-web-main"
    error_message = "The alarm must go and the stream stay."
  }
}

run "stream_limits" {
  command = plan

  variables {
    name = join("", [for n in range(211) : "a"])

    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "N" = [for n in range(999) : "m${n}"] }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].name) == 225
    error_message = "The highest accepted values must work."
  }
}

run "stream_limit_exclude" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { "N" = [for n in range(999) : "m${n}"] }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].exclude_filter) == 1
    error_message = "1,000 names must work."
  }
}

run "stream_limits_statistics" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = concat([{ namespace = "AWS/SQS", metric_names = [for m in range(100) : "x${m}"], statistics = [for p in range(20) : "p${p + 1}"] }], [for n in range(99) : { namespace = "AWS/SQS", metric_names = ["m${n}"], statistics = ["p99"] }])
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_stream.this["main"].statistics_configuration) == 100
    error_message = "The highest accepted values must work."
  }
}

run "stream_china" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws-cn:firehose:cn-north-1:111122223333:deliverystream/a"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = startswith(aws_cloudwatch_metric_stream.this["main"].firehose_arn, "arn:aws-cn:")
    error_message = "Other partitions must work."
  }
}

run "stream_other_region" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  expect_failures = [aws_cloudwatch_metric_stream.this]
}

run "stream_other_account" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:444455556666:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  expect_failures = [aws_cloudwatch_metric_stream.this]
}

run "stream_application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "stream_name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "stream_tags_bad_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "stream_tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "stream_firehose_arn_name" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "my-stream"
        include      = { "AWS/SQS" = [] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_firehose_kms_key_arn_alias" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn         = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include              = { "AWS/SQS" = [] }
        firehose_kms_key_arn = "alias/x"
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_permissions_boundary_arn_name" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn             = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include                  = { "AWS/SQS" = [] }
        permissions_boundary_arn = "Boundary"
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_all_metrics_with_include" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
        all_metrics  = true
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_all_metrics_nothing" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_all_metrics_both" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
        exclude      = { A = [] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_output_format_unknown" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn  = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include       = { "AWS/SQS" = [] }
        output_format = "csv"
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_include_colon" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { ":a" = [] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_include_empty_metric" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { A = [""] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_include_null_list" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { A = null }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_include_long_namespace" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { (join("", [for n in range(256) : "a"])) = [] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_include_long_metric" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { A = [join("", [for n in range(256) : "a"])] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_include_too_many" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { N = [for n in range(1000) : "m${n}"] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_exclude_colon" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { ":a" = [] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_exclude_empty_metric" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { A = [""] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_exclude_null_list" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { A = null }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_exclude_long_namespace" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { (join("", [for n in range(256) : "a"])) = [] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_exclude_long_metric" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { A = [join("", [for n in range(256) : "a"])] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_exclude_too_many" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = {}
        exclude      = { N = [for n in range(1000) : "m${n}"] }
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_too_many" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [for n in range(101) : { namespace = "AWS/SQS", metric_names = ["m${n}"], statistics = ["p99"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_namespace" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "", metric_names = ["A"], statistics = ["p99"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_no_metrics" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = [], statistics = ["p99"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_no_statistics" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A"], statistics = [] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_metrics_101" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = [for n in range(101) : "m${n}"], statistics = ["p99"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_statistics_21" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A"], statistics = [for n in range(21) : "p${n + 1}"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_not_sent" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [{ namespace = "AWS/EC2", metric_names = ["A"], statistics = ["p99"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_null_entry" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        additional_statistics = [null]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_metric_not_sent" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = ["A"] }
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["B"], statistics = ["p99"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_additional_statistics_trimmed_mean_otel" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn          = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include               = { "AWS/SQS" = [] }
        output_format         = "opentelemetry1.0"
        additional_statistics = [{ namespace = "AWS/SQS", metric_names = ["A"], statistics = ["tm90"] }]
      }
    }
  }

  expect_failures = [var.metric_streams]
}

run "stream_alarms_rate_1" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }

    alarms = { thresholds = { main_publish_errors = 1 } }
  }

  expect_failures = [var.alarms]
}

run "stream_alarms_rate_negative" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }

    alarms = { thresholds = { main_publish_errors = -0.1 } }
  }

  expect_failures = [var.alarms]
}

run "stream_alarms_topic" {
  command = plan

  variables {
    metric_streams = {
      main = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics"
        include      = { "AWS/SQS" = [] }
      }
    }

    alarms = { sns_topic_arn = "t" }
  }

  expect_failures = [var.alarms]
}

run "stream_null" {
  command = plan

  variables {
    metric_streams = { main = null }
  }

  expect_failures = [var.metric_streams]
}

run "stream_label_dot" {
  command = plan

  variables {
    metric_streams = { "a.b" = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics", all_metrics = true } }
  }

  expect_failures = [var.metric_streams]
}

run "stream_label_too_long" {
  command = plan

  variables {
    name           = join("", [for n in range(227) : "a"])
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics", all_metrics = true } }
  }

  expect_failures = [var.metric_streams]
}

run "name_238" {
  command = plan

  variables {
    name = join("", [for n in range(229) : "a"])
  }

  assert {
    condition     = length(local.rendered_name) == 238
    error_message = "The longest name must work when nothing uses it."
  }
}

run "stream_key_in_other_region" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  variables {
    metric_streams = {
      main = {
        firehose_arn         = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders-dev-metrics"
        firehose_kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        all_metrics          = true
      }
    }
  }

  assert {
    condition     = local.stream_statements["main"]["UseFirehoseKey"].conditions[0].values == ["firehose.eu-west-1.amazonaws.com"]
    error_message = "The key condition must name the Region of the provider."
  }
}

run "two_streams_and_logs" {
  command = apply

  variables {
    log_sources      = { a = { resource_arn = "arn:aws:s3:::shop-files", log_type = "S3_SERVER_ACCESS_LOGS" } }
    log_destinations = { b = { arn = "arn:aws:s3:::shop-logs" } }
    log_deliveries   = { c = { source = "a", destination = "b" } }

    metric_streams = {
      tool = {
        firehose_arn         = "arn:aws:firehose:us-east-1:111122223333:deliverystream/tool"
        firehose_kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        include              = { "AWS/SQS" = [] }
        output_format        = "opentelemetry1.0"
      }
      archive = {
        firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/archive"
        all_metrics  = true
      }
    }

    alarms = { create = true, disabled = ["archive_publish_errors"] }
  }

  assert {
    condition     = output.metric_stream_names == tomap({ tool = "shop-dev-web-tool", archive = "shop-dev-web-archive" }) && length(output.metric_stream_role_arns) == 2 && length(output.log_delivery_ids) == 1
    error_message = "Logs and several streams must work in one call."
  }

  assert {
    condition     = keys(output.alarm_arns) == tolist(["tool_publish_errors"]) && local.alarms["tool_publish_errors"].dimensions.MetricStreamName == "shop-dev-web-tool"
    error_message = "disabled must skip only its alarm, and each alarm watches its stream."
  }

  assert {
    condition     = local.alarms["tool_publish_errors"].period == 300 && local.alarms["tool_publish_errors"].evaluation_periods == 3 && local.alarms["tool_publish_errors"].datapoints_to_alarm == 2
    error_message = "The alarm must need two bad periods of three."
  }

  assert {
    condition     = jsonencode(local.stream_statements["archive"]) == jsonencode({ PutRecords = { actions = ["firehose:PutRecord", "firehose:PutRecordBatch"], resources = ["arn:aws:firehose:us-east-1:111122223333:deliverystream/archive"] } })
    error_message = "Each role must reach only its own Firehose stream."
  }
}

run "alarms_default_threshold" {
  command = plan

  variables {
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/x", all_metrics = true } }
    alarms         = { create = true }
  }

  assert {
    condition     = local.alarms["main_publish_errors"].threshold == 0
    error_message = "The first failed update must count."
  }
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/x", all_metrics = true } }
    alarms         = { disabled = ["main"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/x", all_metrics = true } }
    alarms         = { thresholds = { main = 0.1 } }
  }

  expect_failures = [var.alarms]
}

run "stream_key_uppercase" {
  command = plan

  variables {
    metric_streams = { Main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/x", all_metrics = true } }
  }

  expect_failures = [var.metric_streams]
}

run "stream_role_extended" {
  command = plan

  variables {
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics", all_metrics = true, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" } }
  }

  assert {
    condition     = length(module.role) == 1
    error_message = "The role must take more policies and a limit."
  }
}

run "stream_policy_name" {
  command = plan

  variables {
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics", all_metrics = true, managed_policy_arns = ["extra"] } }
  }

  expect_failures = [var.metric_streams]
}

run "stream_policy_twice" {
  command = plan

  variables {
    metric_streams = { main = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders-dev-metrics", all_metrics = true, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra", "arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.metric_streams]
}

run "stream_own_role" {
  command = plan

  variables {
    metric_streams = { own = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/metrics", all_metrics = true, role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  assert {
    condition     = length(module.role) == 0 && aws_cloudwatch_metric_stream.this["own"].role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "The stream must use the role of the caller, and the module must create none."
  }
}

run "stream_own_role_with_policies" {
  command = plan

  variables {
    metric_streams = { own = { firehose_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/metrics", all_metrics = true, role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.metric_streams]
}

run "logs_of_other_accounts" {
  command   = apply
  state_key = "accounts"

  variables {
    log_destinations = { archive = { arn = "arn:aws:s3:::shop-dev-archive", allowed_account_ids = ["777788889999", "444455556666"] } }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_destination_policy.this["archive"].delivery_destination_name == "shop-dev-web-archive" && jsondecode(aws_cloudwatch_log_delivery_destination_policy.this["archive"].delivery_destination_policy).Statement == [{ Sid = "AllowCreateDelivery", Effect = "Allow", Principal = { AWS = ["444455556666", "777788889999"] }, Action = ["logs:CreateDelivery"], Resource = output.log_destination_arns["archive"] }]
    error_message = "Only the named accounts may send their logs here."
  }
}

run "no_other_accounts" {
  command   = apply
  state_key = "accounts"

  variables {
    log_destinations = { archive = { arn = "arn:aws:s3:::shop-dev-archive" } }
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery_destination_policy.this) == 0
    error_message = "By default no other account may send logs here."
  }
}

run "sends_to_another_account" {
  command = apply

  variables {
    log_sources    = { app = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ", log_type = "APPLICATION_LOGS" } }
    log_deliveries = { out = { source = "app", destination_arn = "arn:aws:logs:us-east-1:444455556666:delivery-destination:archive", field_delimiter = ",", s3 = { suffix_path = "{yyyy}" } } }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.this["out"].delivery_destination_arn == "arn:aws:logs:us-east-1:444455556666:delivery-destination:archive" && length(aws_cloudwatch_log_delivery_destination.this) == 0
    error_message = "The delivery uses the destination of the other account."
  }
}

run "rejects_a_destination_twice" {
  command = plan

  variables {
    log_sources      = { app = { resource_arn = "arn:aws:bedrock:us-east-1:111122223333:knowledge-base/ABCDEFGHIJ", log_type = "APPLICATION_LOGS" } }
    log_destinations = { archive = { arn = "arn:aws:s3:::shop-dev-archive" } }
    log_deliveries   = { out = { source = "app", destination = "archive", destination_arn = "arn:aws:logs:us-east-1:444455556666:delivery-destination:archive" } }
  }

  expect_failures = [var.log_deliveries]
}

run "rejects_every_account" {
  command = plan

  variables {
    log_destinations = { archive = { arn = "arn:aws:s3:::shop-dev-archive", allowed_account_ids = ["*"] } }
  }

  expect_failures = [var.log_destinations]
}
