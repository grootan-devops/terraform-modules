mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_observabilityadmin_s3_table_integration" {
    defaults = {
      arn                          = "arn:aws:observabilityadmin:us-east-1:111122223333:s3tableintegration/mocked"
      destination_table_bucket_arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/aws-cloudwatch"
    }
  }

  mock_resource "aws_observabilityadmin_telemetry_pipeline" {
    defaults = { arn = "arn:aws:observabilityadmin:us-east-1:111122223333:telemetry-pipeline/mocked" }
  }

  mock_resource "aws_observabilityadmin_telemetry_enrichment" {
    defaults = { aws_resource_explorer_managed_view_arn = "arn:aws:resource-explorer-2:us-east-1:111122223333:managed-view/mocked" }
  }
}

variables {
  application = "platform"
  environment = "dev"
  name        = "cw"
}

run "defaults_create_nothing" {
  command = plan

  assert {
    condition     = length(aws_cloudwatch_log_account_policy.this) + length(aws_cloudwatch_log_storage_tier_policy.this) + length(aws_xray_trace_segment_destination.this) + length(aws_cloudwatch_log_resource_policy.traces) + length(aws_xray_indexing_rule.this) + length(aws_cloudwatch_otel_enrichment.this) + length(aws_cloudwatch_resource_metrics_configuration.this) + length(aws_observabilityadmin_telemetry_enrichment.this) + length(aws_observabilityadmin_telemetry_pipeline.this) + length(aws_observabilityadmin_s3_table_integration.this) + length(aws_cloudwatch_log_s3_table_integration_source.this) + length(module.role) == 0
    error_message = "Without optional inputs nothing may be created."
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0
    error_message = "No key may be read when S3 tables are off."
  }

  assert {
    condition     = output.s3_table_bucket_arn == null && output.s3_table_integration_arn == null && output.resource_explorer_view_arn == null
    error_message = "Outputs of things that are off must be null."
  }
}

run "everything" {
  command = plan

  variables {
    tags = { Team = "platform" }

    log_storage_tier = "INTELLIGENT_TIERING"

    log_policies = {
      mask-emails = {
        type = "DATA_PROTECTION_POLICY"
        document = jsonencode({
          Name    = "mask-emails"
          Version = "2021-06-01"
          Statement = [
            {
              Sid            = "Audit"
              DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
              Operation      = { Audit = { FindingsDestination = {} } }
            },
            {
              Sid            = "Mask"
              DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
              Operation      = { Deidentify = { MaskConfig = {} } }
            },
          ]
        })
      }

      archive = {
        type               = "SUBSCRIPTION_FILTER_POLICY"
        selection_criteria = "LogGroupName NOT IN [\"/aws/kinesisfirehose/log-archive\"]"
        document = jsonencode({
          DestinationArn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/log-archive"
          RoleArn        = "arn:aws:iam::111122223333:role/logs-to-firehose"
          FilterPattern  = ""
        })
      }

      lambda-index = {
        type               = "FIELD_INDEX_POLICY"
        selection_criteria = "LogGroupNamePrefix=\"/aws/lambda/\""
        document           = jsonencode({ Fields = ["requestId"], FieldsV2 = { level = { type = "FACET" } } })
      }

      orders-json = {
        type               = "TRANSFORMER_POLICY"
        selection_criteria = "LogGroupNamePrefix=\"/orders/\""
        document           = jsonencode([{ parseJSON = {} }, { deleteKeys = { withKeys = ["debug"] } }])
      }
    }

    telemetry_enrichment = true

    otel_enrichment = {
      create  = true
      include = { "AWS/RDS" = ["CPUUtilization", "DatabaseConnections"], "AWS/EC2" = [] }
      exclude = { "AWS/EC2" = ["NetworkPacketsIn", "NetworkPacketsOut"] }
    }

    resource_metrics = {
      sessions = {
        resource_arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:sessions"
        metrics      = ["valkey.memory.used", "valkey.commands.processed"]
      }
    }

    pipelines = {
      vpc-flow-ocsf = {
        data_source = { name = "amazon_vpc", type = "flow" }
        processors = jsonencode([
          { ocsf = { version = "1.5", mapping_version = "1.5.0", schema = { vpc_flow = null } } },
        ])
      }
    }

    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

    s3_tables = {
      create  = true
      sources = [{ name = "amazon_vpc", type = "flow" }]
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_account_policy.this) == 4 && aws_cloudwatch_log_account_policy.this["archive"].policy_name == "platform-dev-cw-archive" && aws_cloudwatch_log_account_policy.this["archive"].policy_type == "SUBSCRIPTION_FILTER_POLICY" && aws_cloudwatch_log_account_policy.this["archive"].scope == "ALL"
    error_message = "Each log policy must get its name and type."
  }

  assert {
    condition     = aws_cloudwatch_log_account_policy.this["archive"].selection_criteria == var.log_policies["archive"].selection_criteria && aws_cloudwatch_log_account_policy.this["archive"].policy_document == var.log_policies["archive"].document
    error_message = "The document and the selection must reach AWS unchanged."
  }

  assert {
    condition     = aws_cloudwatch_log_storage_tier_policy.this[0].storage_tier == "INTELLIGENT_TIERING"
    error_message = "The storage tier must be set."
  }

  assert {
    condition     = jsonencode({ for filter in aws_cloudwatch_otel_enrichment.this[0].include_filter : filter.namespace => filter.metric_names }) == jsonencode({ "AWS/EC2" = null, "AWS/RDS" = ["CPUUtilization", "DatabaseConnections"] })
    error_message = "Included metrics must be limited as asked."
  }

  assert {
    condition     = one(aws_cloudwatch_otel_enrichment.this[0].exclude_filter).namespace == "AWS/EC2" && one(aws_cloudwatch_otel_enrichment.this[0].exclude_filter).metric_names == toset(["NetworkPacketsIn", "NetworkPacketsOut"])
    error_message = "Excluded metrics must be passed."
  }

  assert {
    condition     = aws_cloudwatch_resource_metrics_configuration.this["sessions"].resource_arn == var.resource_metrics["sessions"].resource_arn && length(aws_cloudwatch_resource_metrics_configuration.this["sessions"].metric_selection[0].include_metrics) == 2
    error_message = "Detailed metrics must be limited to the chosen names."
  }

  assert {
    condition     = aws_observabilityadmin_s3_table_integration.this[0].encryption[0].sse_algorithm == "aws:kms" && aws_observabilityadmin_s3_table_integration.this[0].encryption[0].kms_key_arn == var.kms_key_arn
    error_message = "S3 tables must use your key."
  }

  assert {
    condition     = keys(aws_cloudwatch_log_s3_table_integration_source.this) == ["amazon_vpc/flow"] && aws_cloudwatch_log_s3_table_integration_source.this["amazon_vpc/flow"].data_source[0].name == "amazon_vpc" && aws_cloudwatch_log_s3_table_integration_source.this["amazon_vpc/flow"].data_source[0].type == "flow"
    error_message = "Only the chosen source may be connected."
  }

  assert {
    condition     = join(",", keys(module.role)) == "pipeline-vpc-flow-ocsf,s3-tables"
    error_message = "There must be one role for each part that needs one."
  }

  assert {
    condition     = local.roles["pipeline-vpc-flow-ocsf"].statements.Process.actions == ["logs:ProcessWithPipeline"] && [for condition in local.roles["pipeline-vpc-flow-ocsf"].statements.Process.conditions : condition.values[0]] == ["111122223333", "amazon_vpc", "flow"]
    error_message = "A pipeline role may only change logs of its own data source."
  }

  assert {
    condition     = local.roles["s3-tables"].source_arn == "arn:aws:logs:us-east-1:111122223333:log-group:*" && local.roles["s3-tables"].statements.WriteTables.actions == ["logs:IntegrateWithS3Table"] && local.roles["s3-tables"].statements.WriteTables.conditions[0].values == ["111122223333"]
    error_message = "The S3 tables role must be limited to this account."
  }
}

run "applied" {
  command = apply

  variables {
    tags = { Team = "platform" }

    log_storage_tier = "INTELLIGENT_TIERING"

    log_policies = {
      mask-emails = {
        type = "DATA_PROTECTION_POLICY"
        document = jsonencode({
          Name    = "mask-emails"
          Version = "2021-06-01"
          Statement = [
            {
              Sid            = "Audit"
              DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
              Operation      = { Audit = { FindingsDestination = {} } }
            },
            {
              Sid            = "Mask"
              DataIdentifier = ["arn:aws:dataprotection::aws:data-identifier/EmailAddress"]
              Operation      = { Deidentify = { MaskConfig = {} } }
            },
          ]
        })
      }

      archive = {
        type               = "SUBSCRIPTION_FILTER_POLICY"
        selection_criteria = "LogGroupName NOT IN [\"/aws/kinesisfirehose/log-archive\"]"
        document = jsonencode({
          DestinationArn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/log-archive"
          RoleArn        = "arn:aws:iam::111122223333:role/logs-to-firehose"
          FilterPattern  = ""
        })
      }

      lambda-index = {
        type               = "FIELD_INDEX_POLICY"
        selection_criteria = "LogGroupNamePrefix=\"/aws/lambda/\""
        document           = jsonencode({ Fields = ["requestId"], FieldsV2 = { level = { type = "FACET" } } })
      }

      orders-json = {
        type               = "TRANSFORMER_POLICY"
        selection_criteria = "LogGroupNamePrefix=\"/orders/\""
        document           = jsonencode([{ parseJSON = {} }, { deleteKeys = { withKeys = ["debug"] } }])
      }
    }

    telemetry_enrichment = true

    otel_enrichment = {
      create  = true
      include = { "AWS/RDS" = ["CPUUtilization", "DatabaseConnections"], "AWS/EC2" = [] }
      exclude = { "AWS/EC2" = ["NetworkPacketsIn", "NetworkPacketsOut"] }
    }

    resource_metrics = {
      sessions = {
        resource_arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:sessions"
        metrics      = ["valkey.memory.used", "valkey.commands.processed"]
      }
    }

    pipelines = {
      vpc-flow-ocsf = {
        data_source = { name = "amazon_vpc", type = "flow" }
        processors = jsonencode([
          { ocsf = { version = "1.5", mapping_version = "1.5.0", schema = { vpc_flow = null } } },
        ])
      }
    }

    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

    s3_tables = {
      create  = true
      sources = [{ name = "amazon_vpc", type = "flow" }]
    }
  }

  assert {
    condition     = aws_observabilityadmin_telemetry_pipeline.this["vpc-flow-ocsf"].name == "vpc-flow-ocsf" && yamldecode(aws_observabilityadmin_telemetry_pipeline.this["vpc-flow-ocsf"].configuration[0].body).pipeline.source.cloudwatch_logs == { aws = { sts_role_arn = "arn:aws:iam::111122223333:role/mocked" }, log_event_metadata = { data_source_name = "amazon_vpc", data_source_type = "flow" } }
    error_message = "The pipeline must read its data source with its role."
  }

  assert {
    condition     = yamldecode(aws_observabilityadmin_telemetry_pipeline.this["vpc-flow-ocsf"].configuration[0].body).pipeline.sink[0].cloudwatch_logs.log_group == "@original" && yamldecode(aws_observabilityadmin_telemetry_pipeline.this["vpc-flow-ocsf"].configuration[0].body).pipeline.processor[0].ocsf.version == "1.5"
    error_message = "The pipeline must run its steps and write back to the same log group."
  }

  assert {
    condition     = aws_observabilityadmin_s3_table_integration.this[0].role_arn == output.role_arns["s3-tables"]
    error_message = "The integration must use its role."
  }

  assert {
    condition     = aws_cloudwatch_log_s3_table_integration_source.this["amazon_vpc/flow"].integration_arn == output.s3_table_integration_arn
    error_message = "Sources must be connected to the integration."
  }

  assert {
    condition     = alltrue([for tags in [aws_observabilityadmin_telemetry_pipeline.this["vpc-flow-ocsf"].tags, aws_observabilityadmin_s3_table_integration.this[0].tags] : tags["ManagedBy"] == "Terraform" && tags["Team"] == "platform"])
    error_message = "Everything that takes tags must have them."
  }

  assert {
    condition     = output.log_policy_names["archive"] == "platform-dev-cw-archive" && length(output.pipeline_arns) == 1
    error_message = "Outputs must describe what exists."
  }

  assert {
    condition     = endswith(output.s3_table_bucket_arn, "bucket/aws-cloudwatch") && output.resource_explorer_view_arn != null
    error_message = "ARNs must be given out."
  }
}

run "aws_key_for_s3_tables" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true }
  }

  assert {
    condition     = aws_observabilityadmin_s3_table_integration.this[0].encryption[0].sse_algorithm == "AES256" && aws_observabilityadmin_s3_table_integration.this[0].encryption[0].kms_key_arn == null
    error_message = "aws_key must use the key of Amazon S3."
  }

  assert {
    condition     = keys(aws_cloudwatch_log_s3_table_integration_source.this) == ["*/*"]
    error_message = "By default all logs must be connected."
  }
}

run "s3_sources_need_create" {
  command = plan

  variables {
    s3_tables = { sources = [{ name = "amazon_vpc", type = "flow" }] }
  }

  assert {
    condition     = length(aws_cloudwatch_log_s3_table_integration_source.this) == 0
    error_message = "No source may be connected while S3 tables are off."
  }
}

run "own_pipeline_body" {
  command = plan

  variables {
    pipelines = {
      from-s3 = { body = yamlencode({ pipeline = { source = { s3 = {} }, sink = [{ cloudwatch_logs = { log_group = "/a" } }] } }) }
    }
  }

  assert {
    condition     = aws_observabilityadmin_telemetry_pipeline.this["from-s3"].configuration[0].body == var.pipelines["from-s3"].body && length(module.role) == 0
    error_message = "Your own configuration must be used unchanged and without a role."
  }
}

run "pipeline_without_steps" {
  command = apply

  variables {
    pipelines = { plain = { data_source = { name = "amazon_vpc", type = "flow" } } }
  }

  assert {
    condition     = !contains(keys(yamldecode(aws_observabilityadmin_telemetry_pipeline.this["plain"].configuration[0].body).pipeline), "processor")
    error_message = "Without steps there must be no processor."
  }
}

run "metric_extraction_and_own_index" {
  command = plan

  variables {
    log_policies = {
      no-emf = {
        type               = "METRIC_EXTRACTION_POLICY"
        selection_criteria = "LogGroupNamePrefix NOT IN [\"/aws/containerinsights\"]"
        document           = jsonencode({ EmbeddedMetricFormat = { Status = "Disabled" } })
      }
      vpc-index = {
        type               = "FIELD_INDEX_POLICY"
        selection_criteria = "DataSourceName = \"amazon_vpc\" AND DataSourceType = \"flow\""
        document           = jsonencode({ Fields = ["srcAddr"] })
      }
      otlp = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ OtlpDestination = { Endpoint = "https://otlp.example.com" }, FilterPattern = "" })
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_account_policy.this) == 3 && aws_cloudwatch_log_account_policy.this["otlp"].selection_criteria == null
    error_message = "All documented forms must be accepted."
  }
}

run "all_detailed_metrics" {
  command = plan

  variables {
    resource_metrics = { all = { resource_arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:a" } }
  }

  assert {
    condition     = length(aws_cloudwatch_resource_metrics_configuration.this["all"].metric_selection) == 0
    error_message = "An empty list must mean all metrics."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "a b"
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
    name = "a:b"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    name = join("", [for i in range(143) : "a"])
  }

  expect_failures = [var.name]
}

run "accepts_longest_name" {
  command = plan

  variables {
    name = join("", [for i in range(142) : "a"])

    log_policies = {
      (join("", [for i in range(100) : "k"])) = {
        type     = "TRANSFORMER_POLICY"
        document = jsonencode([{ parseJSON = {} }])
      }
    }
  }

  assert {
    condition     = length(values(output.log_policy_names)[0]) == 256
    error_message = "The longest name and label must fit the limit of AWS."
  }
}

run "rejects_aws_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "1" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_value" {
  command = plan

  variables {
    tags = { x = "a;b" }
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

run "rejects_encryption" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "rejects_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
    s3_tables   = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_s3_tables_without_key" {
  command = plan

  variables {
    s3_tables = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_without_s3_tables" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_key_with_aws_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    encryption  = "aws_key"
    s3_tables   = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_disabled_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_pending_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "PendingDeletion"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "rejects_aws_managed_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "rejects_asymmetric_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "rejects_signing_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "rejects_foreign_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "rejects_key_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "rejects_key_partition" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    s3_tables   = { create = true }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "rejects_policy_key" {
  command = plan

  variables {
    log_policies = { "a:b" = { type = "FIELD_INDEX_POLICY", document = jsonencode({ Fields = ["a"] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_retention_policy" {
  command = plan

  variables {
    log_policies = { "x" = { type = "RETENTION_POLICY", document = jsonencode({ retentionInDays = 90 }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_document_text" {
  command = plan

  variables {
    log_policies = { "x" = { type = "FIELD_INDEX_POLICY", document = "text" } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_transformer_object" {
  command = plan

  variables {
    log_policies = { "x" = { type = "TRANSFORMER_POLICY", document = jsonencode({ parseJSON = {} }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_different_identifiers" {
  command = plan

  variables {
    log_policies = { "x" = { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = ["a"], Operation = { Audit = { FindingsDestination = {} } } }, { DataIdentifier = ["b"], Operation = { Deidentify = { MaskConfig = {} } } }] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_mask_only" {
  command = plan

  variables {
    log_policies = { "x" = { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = ["a"], Operation = { Deidentify = { MaskConfig = {} } } }] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_two_audits" {
  command = plan

  variables {
    log_policies = { "x" = { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = ["a"], Operation = { Audit = { FindingsDestination = {} } } }, { DataIdentifier = ["a"], Operation = { Audit = { FindingsDestination = {} } } }] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_two_masks" {
  command = plan

  variables {
    log_policies = { "x" = { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = ["a"], Operation = { Deidentify = { MaskConfig = {} } } }, { DataIdentifier = ["a"], Operation = { Deidentify = { MaskConfig = {} } } }] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_long_document" {
  command = plan

  variables {
    log_policies = { "x" = { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = [for i in range(1000) : "identifier-with-a-long-name-${i}"], Operation = { Audit = { FindingsDestination = {} } } }, { DataIdentifier = [for i in range(1000) : "identifier-with-a-long-name-${i}"], Operation = { Deidentify = { MaskConfig = {} } } }] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_no_destination" {
  command = plan

  variables {
    log_policies = { "x" = { type = "SUBSCRIPTION_FILTER_POLICY", document = jsonencode({ FilterPattern = "" }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_two_destination_kinds" {
  command = plan

  variables {
    log_policies = { "x" = { type = "SUBSCRIPTION_FILTER_POLICY", document = jsonencode({ DestinationArn = "a", OtlpDestination = {} }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_empty_index" {
  command = plan

  variables {
    log_policies = { "x" = { type = "FIELD_INDEX_POLICY", document = jsonencode({ Fields = [] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_empty_extraction" {
  command = plan

  variables {
    log_policies = { "x" = { type = "METRIC_EXTRACTION_POLICY", document = jsonencode({ a = "b" }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_data_protection_selection" {
  command = plan

  variables {
    log_policies = { "x" = { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = ["a"], Operation = { Audit = { FindingsDestination = {} } } }, { DataIdentifier = ["a"], Operation = { Deidentify = { MaskConfig = {} } } }] }), selection_criteria = "LogGroupNamePrefix=\"/a\"" } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_subscription_prefix" {
  command = plan

  variables {
    log_policies = { "x" = { type = "SUBSCRIPTION_FILTER_POLICY", document = jsonencode({ DestinationArn = "a" }), selection_criteria = "LogGroupNamePrefix=\"/a\"" } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_two_subscriptions" {
  command = plan

  variables {
    log_policies = { for key in ["a", "b"] : key => { type = "SUBSCRIPTION_FILTER_POLICY", document = jsonencode({ DestinationArn = "a" }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_two_data_protections" {
  command = plan

  variables {
    log_policies = { for key in ["a", "b"] : key => { type = "DATA_PROTECTION_POLICY", document = jsonencode({ Statement = [{ DataIdentifier = ["a"], Operation = { Audit = { FindingsDestination = {} } } }, { DataIdentifier = ["a"], Operation = { Deidentify = { MaskConfig = {} } } }] }) } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_index_for_all_and_prefix" {
  command = plan

  variables {
    log_policies = {
      a = { type = "FIELD_INDEX_POLICY", document = jsonencode({ Fields = ["a"] }) }
      b = { type = "FIELD_INDEX_POLICY", document = jsonencode({ Fields = ["a"] }), selection_criteria = "LogGroupNamePrefix=\"/a\"" }
    }
  }

  expect_failures = [var.log_policies]
}

run "rejects_many_transformers" {
  command = plan

  variables {
    log_policies = { for i in range(21) : "t${i}" => { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]), selection_criteria = "LogGroupNamePrefix=\"/${i}/\"" } }
  }

  expect_failures = [var.log_policies]
}

run "rejects_null_policy" {
  command = plan

  variables {
    log_policies = { a = null }
  }

  expect_failures = [var.log_policies]
}

run "traces_on" {
  command   = apply
  state_key = "traces"

  variables {
    transaction_search = { enabled = true, indexed_percent = 5 }
  }

  assert {
    condition     = aws_xray_trace_segment_destination.this[0].destination == "CloudWatchLogs" && aws_xray_indexing_rule.this[0].name == "Default" && aws_xray_indexing_rule.this[0].rule[0].probabilistic[0].desired_sampling_percentage == 5
    error_message = "Traces must go to CloudWatch, with 5 percent indexed."
  }

  assert {
    condition     = aws_cloudwatch_log_resource_policy.traces[0].policy_name == "platform-dev-cw-transaction-search" && jsondecode(aws_cloudwatch_log_resource_policy.traces[0].policy_document).Statement[0].Principal.Service == "xray.amazonaws.com" && jsondecode(aws_cloudwatch_log_resource_policy.traces[0].policy_document).Statement[0].Condition.ArnLike["aws:SourceArn"] == "arn:aws:xray:us-east-1:111122223333:*" && jsondecode(aws_cloudwatch_log_resource_policy.traces[0].policy_document).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "111122223333" && contains(jsondecode(aws_cloudwatch_log_resource_policy.traces[0].policy_document).Statement[0].Resource, "arn:aws:logs:us-east-1:111122223333:log-group:aws/spans:*")
    error_message = "Only X-Ray of this account may write the traces."
  }
}

run "traces_off_again" {
  command   = apply
  state_key = "traces"

  variables {
    transaction_search = { enabled = false }
  }

  assert {
    condition     = aws_xray_trace_segment_destination.this[0].destination == "XRay" && length(aws_cloudwatch_log_resource_policy.traces) == 0 && length(aws_xray_indexing_rule.this) == 0
    error_message = "Traces must go to X-Ray again."
  }
}

run "traces_without_percent" {
  command = plan

  variables {
    transaction_search = { enabled = true }
  }

  assert {
    condition     = length(aws_xray_indexing_rule.this) == 0
    error_message = "Without indexed_percent the rule stays as it is."
  }
}

run "rejects_index_above_100" {
  command = plan

  variables {
    transaction_search = { enabled = true, indexed_percent = 101 }
  }

  expect_failures = [var.transaction_search]
}

run "rejects_index_below_0" {
  command = plan

  variables {
    transaction_search = { enabled = true, indexed_percent = -1 }
  }

  expect_failures = [var.transaction_search]
}

run "rejects_index_while_off" {
  command = plan

  variables {
    transaction_search = { enabled = false, indexed_percent = 1 }
  }

  expect_failures = [var.transaction_search]
}

run "rejects_storage_tier" {
  command = plan

  variables {
    log_storage_tier = "GLACIER"
  }

  expect_failures = [var.log_storage_tier]
}

run "rejects_include_colon" {
  command = plan

  variables {
    otel_enrichment = { create = true, include = { ":AWS" = [] } }
  }

  expect_failures = [var.otel_enrichment]
}

run "rejects_exclude_empty_metric" {
  command = plan

  variables {
    otel_enrichment = { create = true, exclude = { "AWS/EC2" = [""] } }
  }

  expect_failures = [var.otel_enrichment]
}

run "rejects_many_namespaces" {
  command = plan

  variables {
    otel_enrichment = { create = true, include = { for i in range(101) : "N${i}" => [] } }
  }

  expect_failures = [var.otel_enrichment]
}

run "rejects_filters_while_off" {
  command = plan

  variables {
    otel_enrichment = { include = { "AWS/EC2" = [] } }
  }

  expect_failures = [var.otel_enrichment]
}

run "rejects_metrics_of_cluster" {
  command = plan

  variables {
    resource_metrics = { a = { resource_arn = "arn:aws:elasticache:us-east-1:111122223333:cluster:a" } }
  }

  expect_failures = [var.resource_metrics]
}

run "rejects_many_metrics" {
  command = plan

  variables {
    resource_metrics = { a = { resource_arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:a", metrics = [for i in range(501) : "m${i}"] } }
  }

  expect_failures = [var.resource_metrics]
}

run "rejects_metrics_twice" {
  command = plan

  variables {
    resource_metrics = { for key in ["a", "b"] : key => { resource_arn = "arn:aws:elasticache:us-east-1:111122223333:replicationgroup:a" } }
  }

  expect_failures = [var.resource_metrics]
}

run "rejects_pipeline_name" {
  command = plan

  variables {
    pipelines = { "AB" = { data_source = { name = "amazon_vpc", type = "flow" } } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_empty" {
  command = plan

  variables {
    pipelines = { "abc" = {} }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_both" {
  command = plan

  variables {
    pipelines = { "abc" = { data_source = { name = "amazon_vpc", type = "flow" }, body = yamlencode({ pipeline = { source = {}, sink = [] } }) } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_steps" {
  command = plan

  variables {
    pipelines = { "abc" = { data_source = { name = "amazon_vpc", type = "flow" }, processors = "{}" } }
  }

  expect_failures = [var.pipelines]
}

run "pipeline_with_100_steps" {
  command = plan

  variables {
    pipelines = { "abc" = { data_source = { name = "amazon_vpc", type = "flow" }, role = { arn = "arn:aws:iam::111122223333:role/pipeline" }, processors = jsonencode([for i in range(100) : { a = {} }]) } }
  }

  assert {
    condition     = length(yamldecode(local.pipeline_bodies["abc"]).pipeline.processor) == 100
    error_message = "AWS allows 100 steps in a pipeline for logs."
  }
}

run "rejects_pipeline_many_steps" {
  command = plan

  variables {
    pipelines = { "abc" = { data_source = { name = "amazon_vpc", type = "flow" }, processors = jsonencode([for i in range(101) : { a = {} }]) } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_steps_with_body" {
  command = plan

  variables {
    pipelines = { "abc" = { body = yamlencode({ pipeline = { source = {}, sink = [] } }), processors = jsonencode([{ a = {} }]) } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_source_name" {
  command = plan

  variables {
    pipelines = { "abc" = { data_source = { name = "", type = "flow" } } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_body" {
  command = plan

  variables {
    pipelines = { "abc" = { body = "text" } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_long_body" {
  command = plan

  variables {
    pipelines = { "abc" = { body = yamlencode({ pipeline = { source = { a = join("", [for i in range(1000) : "0123456789012345678901234567890"]) }, sink = [] } }) } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipelines_same_source" {
  command = plan

  variables {
    pipelines = { for key in ["abc", "abd"] : key => { data_source = { name = "amazon_vpc", type = "flow" } } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_s3_source_empty" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true, sources = [{ name = "", type = "flow" }] }
  }

  expect_failures = [var.s3_tables]
}

run "rejects_s3_source_overlap" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true, sources = [{ name = "*", type = "*" }, { name = "amazon_vpc", type = "flow" }] }
  }

  expect_failures = [var.s3_tables]
}

run "alarms_off" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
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
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = keys(local.alarms) == ["subscription_delivery_errors", "subscription_delivery_throttling", "transformation_errors", "vpc-flow_errors", "vpc-flow_warnings"]
    error_message = "Every alarm with a default must exist, and none that needs a threshold."
  }

  assert {
    condition     = length(output.alarm_arns) == 5
    error_message = "Outputs must have every alarm."
  }
}

run "alarms_all_disabled" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { create = true, disabled = ["subscription_delivery_errors", "subscription_delivery_throttling", "transformation_errors", "vpc-flow_errors", "vpc-flow_warnings"], thresholds = { vpc-flow_errors = 7 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "disabled must win, also over a threshold."
  }
}

run "alarms_one_disabled" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { create = true, disabled = ["vpc-flow_warnings"] }
  }

  assert {
    condition     = !contains(keys(local.alarms), "vpc-flow_warnings") && length(local.alarms) == 4
    error_message = "Only this alarm may go."
  }
}

run "alarms_threshold_changed" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { create = true, thresholds = { vpc-flow_warnings = 42 } }
  }

  assert {
    condition     = local.alarms["vpc-flow_warnings"].threshold == 42 && endswith(local.alarms["vpc-flow_warnings"].description, "Threshold: 42.")
    error_message = "Alarm and description must have the new threshold."
  }
}

run "alarms_bad_topic" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { disabled = ["nope"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { thresholds = { nope = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero_threshold" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { thresholds = { vpc-flow_errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_values" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    log_policies = {
      archive = {
        type     = "SUBSCRIPTION_FILTER_POLICY"
        document = jsonencode({ DestinationArn = "arn:aws:lambda:us-east-1:111122223333:function:logs", FilterPattern = "" })
      }
      json = { type = "TRANSFORMER_POLICY", document = jsonencode([{ parseJSON = {} }]) }
    }

    alarms = { create = true }
  }

  assert {
    condition     = local.alarms["vpc-flow_errors"].metric_queries.q1.expression == "SELECT SUM(PipelineErrors) FROM SCHEMA(\"AWS/Observability Admin\", PipelineName) WHERE PipelineName = 'vpc-flow'" && local.alarms["vpc-flow_warnings"].metric_queries.q1.expression == "SELECT SUM(PipelineWarnings) FROM SCHEMA(\"AWS/Observability Admin\", PipelineName) WHERE PipelineName = 'vpc-flow'"
    error_message = "Pipeline alarms must watch only this pipeline."
  }

  assert {
    condition     = local.alarms["subscription_delivery_errors"].metric_queries.q1.expression == "SELECT SUM(DeliveryErrors) FROM \"AWS/Logs\" WHERE PolicyLevel = 'AccountPolicy'" && local.alarms["subscription_delivery_throttling"].metric_queries.q1.expression == "SELECT SUM(DeliveryThrottling) FROM \"AWS/Logs\" WHERE PolicyLevel = 'AccountPolicy'" && local.alarms["transformation_errors"].metric_queries.q1.expression == "SELECT SUM(TransformationErrors) FROM \"AWS/Logs\" WHERE PolicyLevel = 'AccountPolicy'"
    error_message = "Policy alarms must watch only account policies."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.threshold == 1 && alarm.comparison_operator == "GreaterThanOrEqualToThreshold" && alarm.treat_missing_data == "notBreaching"])
    error_message = "One error must be enough, and no data is good."
  }
}

run "alarms_without_policy" {
  command = plan

  variables {
    alarms = { disabled = ["subscription_delivery_errors"] }
  }

  expect_failures = [var.alarms]
}

run "roles_extended" {
  command = plan

  variables {
    encryption = "aws_key"
    pipelines  = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" } }
    s3_tables  = { create = true, managed_policy_arns = ["arn:aws:iam::111122223333:policy/limit"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/extra" }
  }

  assert {
    condition     = { for key, role in local.roles : key => concat(role.managed_policy_arns, [role.permissions_boundary_arn]) } == { pipeline-vpc-flow = ["arn:aws:iam::111122223333:policy/extra", "arn:aws:iam::111122223333:policy/limit"], s3-tables = ["arn:aws:iam::111122223333:policy/limit", "arn:aws:iam::111122223333:policy/extra"] }
    error_message = "Each role must get its own policies and limit."
  }
}

run "roles_not_extended" {
  command = plan

  variables {
    encryption = "aws_key"
    pipelines  = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" } } }
    s3_tables  = { create = true }
  }

  assert {
    condition     = alltrue([for role in values(local.roles) : length(role.managed_policy_arns) == 0 && role.permissions_boundary_arn == null])
    error_message = "Nothing may be added by default."
  }
}

run "rejects_pipeline_policy" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" }, managed_policy_arns = ["extra"] } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_policy_twice" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra", "arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_boundary" {
  command = plan

  variables {
    pipelines = { vpc-flow = { data_source = { name = "amazon_vpc", type = "flow" }, permissions_boundary_arn = "limit" } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_policy_with_body" {
  command = plan

  variables {
    pipelines = { own-body = { body = "pipeline: {}", managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_pipeline_boundary_with_body" {
  command = plan

  variables {
    pipelines = { own-body = { body = "pipeline: {}", permissions_boundary_arn = "arn:aws:iam::111122223333:policy/limit" } }
  }

  expect_failures = [var.pipelines]
}

run "rejects_s3_tables_policy" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true, managed_policy_arns = ["extra"] }
  }

  expect_failures = [var.s3_tables]
}

run "rejects_s3_tables_policy_twice" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra", "arn:aws:iam::111122223333:policy/extra"] }
  }

  expect_failures = [var.s3_tables]
}

run "rejects_s3_tables_boundary" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true, permissions_boundary_arn = "limit" }
  }

  expect_failures = [var.s3_tables]
}

run "own_roles" {
  command = plan

  variables {
    encryption = "aws_key"
    pipelines  = { flow = { data_source = { name = "amazon_vpc", type = "flow" }, role = { arn = "arn:aws:iam::111122223333:role/own" } } }
    s3_tables  = { create = true, role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = length(module.role) == 0 && strcontains(aws_observabilityadmin_telemetry_pipeline.this["flow"].configuration[0].body, "arn:aws:iam::111122223333:role/own") && aws_observabilityadmin_s3_table_integration.this[0].role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "Pipelines and tables must use the roles of the caller, and the module must create none."
  }
}

run "own_role_not_an_arn" {
  command = plan

  variables {
    encryption = "aws_key"
    s3_tables  = { create = true, role = { arn = "own" } }
  }

  expect_failures = [var.s3_tables]
}
