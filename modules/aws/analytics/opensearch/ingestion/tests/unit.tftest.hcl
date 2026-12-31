variables {
  application    = "shop"
  environment    = "dev"
  name           = "logs"
  kms_key_arn    = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  source_data    = { http = {} }
  sink           = { domain = { arn = "arn:aws:es:eu-west-1:111122223333:domain/shop-logs", endpoint = "https://vpc-shop-logs.eu-west-1.es.amazonaws.com", index = "logs-%%{yyyy.MM.dd}" } }
  failed_records = { bucket_arn = "arn:aws:s3:::shop-failed" }
  network        = { subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] }
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/pipeline" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_osis_pipeline" {
    defaults = { pipeline_arn = "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs", ingest_endpoint_urls = ["shop-dev-logs-abc.eu-west-1.osis.amazonaws.com"] }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_osis_pipeline.this.pipeline_name == "shop-dev-logs" && aws_osis_pipeline.this.min_units == 1 && aws_osis_pipeline.this.max_units == 4 && aws_osis_pipeline.this.pipeline_role_arn == "arn:aws:iam::111122223333:role/pipeline" && !aws_osis_pipeline.this.buffer_options[0].persistent_buffer_enabled && length(aws_osis_pipeline.this.encryption_at_rest_options) == 0 && !aws_osis_pipeline.this.log_publishing_options[0].is_logging_enabled && length(aws_osis_pipeline.this.log_publishing_options[0].cloudwatch_log_destination) == 0
    error_message = "One unit, no buffer and no log."
  }

  assert {
    condition     = jsonencode(sort(aws_osis_pipeline.this.vpc_options[0].subnet_ids)) == jsonencode(["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]) && aws_osis_pipeline.this.vpc_options[0].vpc_endpoint_management == "SERVICE" && jsonencode(aws_osis_pipeline.this.vpc_options[0].security_group_ids) == jsonencode(["sg-0123456789abcdef0"])
    error_message = "The address is in your VPC."
  }

  assert {
    condition     = jsonencode(aws_osis_pipeline.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-logs" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body)) == jsonencode({ main = { sink = [{ opensearch = { aws = { region = "eu-west-1" }, dlq = { s3 = { bucket = "shop-failed", key_path_prefix = "failed", region = "eu-west-1" } }, hosts = ["https://vpc-shop-logs.eu-west-1.es.amazonaws.com"], index = "logs-%%{yyyy.MM.dd}" } }], source = { http = { path = "/ingest" } } }, version = "2" })
    error_message = "The definition must be complete."
  }

  assert {
    condition     = jsonencode(keys(local.role_statements)) == jsonencode(["LookAtDomain", "WriteDomain", "WriteFiles"]) && jsonencode(local.role_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-failed/failed/*"]) && jsonencode(local.role_statements.WriteDomain.resources) == jsonencode(["arn:aws:es:eu-west-1:111122223333:domain/shop-logs/*"])
    error_message = "Only the domain and the bucket."
  }

  assert {
    condition     = length(module.logs) + length(output.alarm_arns) + length(aws_osis_resource_policy.this) + length(aws_osis_pipeline_endpoint.this) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "shop-dev-logs" && output.arn == "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs" && output.role_arn == "arn:aws:iam::111122223333:role/pipeline" && jsonencode(output.ingest_urls) == jsonencode(["https://shop-dev-logs-abc.eu-west-1.osis.amazonaws.com/ingest"]) && jsonencode(jsondecode(output.producer_policy_json).Statement[0]) == jsonencode({ Action = ["osis:Ingest"], Effect = "Allow", Resource = ["arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs", "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs/*"], Sid = "SendRecords" })
    error_message = "The outputs must be there."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags                = { Team = "search" }
    source_data         = { otel = { signal = "traces" } }
    processors          = jsonencode([{ grok = { match = { message = ["x"] } } }])
    units               = { min = 2, max = 384 }
    persistent_buffer   = true
    extra_vpcs          = { tools = { subnet_ids = ["subnet-0123456789abcdef2"], security_group_ids = ["sg-0123456789abcdef2"] } }
    allowed_account_ids = ["777788889999", "444455556666"]
    access              = { CallModel = { actions = ["bedrock:InvokeModel"], resources = ["arn:aws:bedrock:eu-west-1::foundation-model/x"] } }
    logs                = { create = true, retention_in_days = 7 }
    alarms              = { create = true, disabled = ["max_units"], thresholds = { failed_records = 10 } }

    sink = {
      collection = { arn = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123", endpoint = "https://abc123.aoss.eu-west-1.on.aws", name = "shop-search", index = "traces", document_id = "$${id}" }
      s3         = { bucket_arn = "arn:aws:s3:::shop-copy", path = "traces/%%{yyyy}/", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
    }

    failed_records = { bucket_arn = "arn:aws:s3:::shop-failed", path = "bad/", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
    pipeline_role  = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  assert {
    condition     = aws_osis_pipeline.this.buffer_options[0].persistent_buffer_enabled && aws_osis_pipeline.this.encryption_at_rest_options[0].kms_key_arn == var.kms_key_arn && aws_osis_pipeline.this.max_units == 384 && aws_osis_pipeline.this.log_publishing_options[0].is_logging_enabled && aws_osis_pipeline.this.log_publishing_options[0].cloudwatch_log_destination[0].log_group == "/aws/vendedlogs/OpenSearchIngestion/shop-dev-logs/pipeline"
    error_message = "Buffer, key and log must reach AWS."
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[0]) == jsonencode({ opensearch = { aws = { region = "eu-west-1", serverless = true, serverless_options = { network_policy_name = "shop-dev-logs" } }, dlq = { s3 = { bucket = "shop-failed", key_path_prefix = "bad", region = "eu-west-1" } }, document_id = "$${id}", hosts = ["https://abc123.aoss.eu-west-1.on.aws"], index = "traces" } })
    error_message = "A collection needs the network policy of the pipeline."
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[1]) == jsonencode({ s3 = { aws = { region = "eu-west-1" }, bucket = "shop-copy", codec = { ndjson = null }, compression = "gzip", object_key = { path_prefix = "traces/%%{yyyy}/" }, threshold = { event_collect_timeout = "300s", maximum_size = "50mb" } } }) && jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source) == jsonencode({ otel_trace_source = { path = "/v1/traces" } }) && jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.processor) == jsonencode([{ grok = { match = { message = ["x"] } } }])
    error_message = "A copy in S3 and the processors."
  }

  assert {
    condition     = jsonencode(keys(local.role_statements)) == jsonencode(["CallModel", "EncryptFiles", "OpenNetworkOfCollection", "UseBufferKey", "WriteCollection", "WriteFiles"]) && jsonencode(local.role_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-copy/traces/*", "arn:aws:s3:::shop-failed/bad/*"]) && length(local.role_statements.EncryptFiles.resources) == 1 && local.role_statements.EncryptFiles.conditions[0].values[0] == "s3.eu-west-1.amazonaws.com"
    error_message = "Only what the inputs name."
  }

  assert {
    condition     = jsonencode(local.role_statements.OpenNetworkOfCollection) == jsonencode({ actions = ["aoss:BatchGetCollection", "aoss:CreateSecurityPolicy", "aoss:GetSecurityPolicy", "aoss:UpdateSecurityPolicy"], conditions = [{ test = "StringEquals", values = ["shop-search"], variable = "aoss:collection" }], resources = ["*"] })
    error_message = "Only policies of this collection."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_osis_resource_policy.this[0].policy).Statement) == jsonencode([{ Action = "osis:CreatePipelineEndpoint", Effect = "Allow", Principal = { AWS = ["444455556666", "777788889999"] }, Resource = "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs", Sid = "ConnectOtherAccounts" }]) && jsonencode(aws_osis_pipeline_endpoint.this["tools"].vpc_options[0].subnet_ids) == jsonencode(["subnet-0123456789abcdef2"])
    error_message = "Other VPCs and accounts."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["failed_records", "refused_documents", "refused_senders"]) && local.alarms["failed_records"].threshold == 10 && local.alarms["refused_senders"].metric_name == "main.osis_sigv4_auth.httpAuthFailure.count" && local.alarms["failed_records"].namespace == "AWS/OSIS" && jsonencode(local.alarms["failed_records"].dimensions) == jsonencode({ PipelineName = "shop-dev-logs" })
    error_message = "The alarms fit the source and the sink."
  }

  assert {
    condition     = output.ingest_urls[0] == "https://shop-dev-logs-abc.eu-west-1.osis.amazonaws.com/v1/traces"
    error_message = "The address has the path."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_osis_pipeline.this.pipeline_name == "shop-dev-logs" && aws_osis_pipeline.this.min_units == 1 && aws_osis_pipeline.this.max_units == 4 && aws_osis_pipeline.this.pipeline_role_arn == "arn:aws:iam::111122223333:role/pipeline" && !aws_osis_pipeline.this.buffer_options[0].persistent_buffer_enabled && length(aws_osis_pipeline.this.encryption_at_rest_options) == 0 && !aws_osis_pipeline.this.log_publishing_options[0].is_logging_enabled && length(aws_osis_pipeline.this.log_publishing_options[0].cloudwatch_log_destination) == 0
    error_message = "One unit, no buffer and no log."
  }

  assert {
    condition     = jsonencode(sort(aws_osis_pipeline.this.vpc_options[0].subnet_ids)) == jsonencode(["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]) && aws_osis_pipeline.this.vpc_options[0].vpc_endpoint_management == "SERVICE" && jsonencode(aws_osis_pipeline.this.vpc_options[0].security_group_ids) == jsonencode(["sg-0123456789abcdef0"])
    error_message = "The address is in your VPC."
  }

  assert {
    condition     = jsonencode(aws_osis_pipeline.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-logs" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body)) == jsonencode({ main = { sink = [{ opensearch = { aws = { region = "eu-west-1" }, dlq = { s3 = { bucket = "shop-failed", key_path_prefix = "failed", region = "eu-west-1" } }, hosts = ["https://vpc-shop-logs.eu-west-1.es.amazonaws.com"], index = "logs-%%{yyyy.MM.dd}" } }], source = { http = { path = "/ingest" } } }, version = "2" })
    error_message = "The definition must be complete."
  }

  assert {
    condition     = jsonencode(keys(local.role_statements)) == jsonencode(["LookAtDomain", "WriteDomain", "WriteFiles"]) && jsonencode(local.role_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-failed/failed/*"]) && jsonencode(local.role_statements.WriteDomain.resources) == jsonencode(["arn:aws:es:eu-west-1:111122223333:domain/shop-logs/*"])
    error_message = "Only the domain and the bucket."
  }

  assert {
    condition     = length(module.logs) + length(output.alarm_arns) + length(aws_osis_resource_policy.this) + length(aws_osis_pipeline_endpoint.this) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "shop-dev-logs" && output.arn == "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs" && output.role_arn == "arn:aws:iam::111122223333:role/pipeline" && jsonencode(output.ingest_urls) == jsonencode(["https://shop-dev-logs-abc.eu-west-1.osis.amazonaws.com/ingest"]) && jsonencode(jsondecode(output.producer_policy_json).Statement[0]) == jsonencode({ Action = ["osis:Ingest"], Effect = "Allow", Resource = ["arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs", "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs/*"], Sid = "SendRecords" })
    error_message = "The outputs must be there."
  }
}

run "files" {
  command   = apply
  state_key = "files"

  variables {
    source_data    = { s3 = { queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:files", url = "https://sqs.eu-west-1.amazonaws.com/111122223333/files" }, bucket_arns = ["arn:aws:s3:::shop-files"], format = "lines", kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"] } }
    network        = {}
    sink           = { s3 = { bucket_arn = "arn:aws:s3:::shop-out" } }
    failed_records = null
    encryption     = "aws_key"
    kms_key_arn    = null
    alarms         = { create = true }
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source) == jsonencode({ s3 = { acknowledgments = true, aws = { region = "eu-west-1" }, codec = { newline = null }, compression = "automatic", notification_type = "sqs", sqs = { queue_url = "https://sqs.eu-west-1.amazonaws.com/111122223333/files", visibility_duplication_protection = true } } }) && length(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink) == 1
    error_message = "The queue names the files."
  }

  assert {
    condition     = jsonencode(keys(local.role_statements)) == jsonencode(["DecryptFiles", "ListBuckets", "ReadFiles", "ReadQueue", "WriteFiles"]) && jsonencode(local.role_statements.ReadFiles.resources) == jsonencode(["arn:aws:s3:::shop-files/*"]) && jsonencode(local.role_statements.ReadQueue.resources) == jsonencode(["arn:aws:sqs:eu-west-1:111122223333:files"]) && jsonencode(local.role_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::shop-out/*"])
    error_message = "Only this queue and these buckets."
  }

  assert {
    condition     = length(aws_osis_pipeline.this.vpc_options) + length(output.ingest_urls) + length(data.aws_kms_key.this) == 0 && output.producer_policy_json == null && jsonencode(keys(output.alarm_arns)) == jsonencode(["buffer_full", "failed_files", "max_units"])
    error_message = "Nobody sends to a pipeline that reads."
  }
}

run "stream" {
  command   = apply
  state_key = "stream"

  variables {
    source_data = { kinesis = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    network     = {}
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source) == jsonencode({ kinesis_data_streams = { acknowledgments = true, aws = { region = "eu-west-1" }, codec = { json = null }, consumer_strategy = "polling", polling = { idle_time_between_reads = "250ms", max_polling_records = 10000 }, streams = [{ initial_position = "LATEST", stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders" }] } }) && local.role_statements.DecryptStream.conditions[0].values[0] == "kinesis.eu-west-1.amazonaws.com" && !contains(keys(local.role_statements), "ReadAsConsumer") && !contains(local.role_statements.ReadStream.actions, "kinesis:RegisterStreamConsumer")
    error_message = "The shared way costs nothing more."
  }
}

run "stream_fan_out" {
  command   = apply
  state_key = "stream"

  variables {
    source_data = { kinesis = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders", from_start = true, fan_out = true } }
    network     = {}
  }

  assert {
    condition     = yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source.kinesis_data_streams.consumer_strategy == "fan-out" && !can(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source.kinesis_data_streams.polling) && yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source.kinesis_data_streams.streams[0].initial_position == "EARLIEST" && contains(local.role_statements.ReadStream.actions, "kinesis:RegisterStreamConsumer") && local.role_statements.ReadAsConsumer.resources[1] == "arn:aws:kinesis:eu-west-1:111122223333:stream/orders/consumer/*" && !contains(keys(local.role_statements), "DecryptStream")
    error_message = "An own consumer needs its rights."
  }
}

run "table" {
  command   = apply
  state_key = "table"

  variables {
    source_data = { dynamodb = { table_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", export_bucket = { arn = "arn:aws:s3:::shop-export", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } } }
    network     = {}
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source.dynamodb.tables) == jsonencode([{ export = { s3_bucket = "shop-export", s3_prefix = "export/", s3_sse_kms_key_id = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }, stream = { start_position = "LATEST" }, table_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" }])
    error_message = "First the whole table, then the changes."
  }

  assert {
    condition     = yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[0].opensearch.document_id == "$${getMetadata(\"primary_key\")}" && yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[0].opensearch.action == "$${getMetadata(\"opensearch_action\")}" && yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[0].opensearch.document_version_type == "external"
    error_message = "A deleted item must go in OpenSearch too."
  }

  assert {
    condition     = jsonencode(keys(local.role_statements)) == jsonencode(["DecryptTable", "LookAtDomain", "LookAtExport", "LookAtTable", "ReadChanges", "UseExportFiles", "UseExportKey", "WriteDomain", "WriteFiles"]) && contains(local.role_statements.LookAtTable.actions, "dynamodb:ExportTableToPointInTime") && jsonencode(local.role_statements.UseExportFiles.resources) == jsonencode(["arn:aws:s3:::shop-export/export/*"])
    error_message = "The rights for the export."
  }
}

run "table_changes_only" {
  command   = apply
  state_key = "table"

  variables {
    source_data = { dynamodb = { table_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders" } }
    network     = {}
    sink        = { domain = { arn = "arn:aws:es:eu-west-1:111122223333:domain/shop-logs", endpoint = "x.eu-west-1.es.amazonaws.com", index = "orders", document_id = "$${number}" } }
  }

  assert {
    condition     = !can(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source.dynamodb.tables[0].export) && yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[0].opensearch.document_id == "$${number}" && jsonencode(local.role_statements.LookAtTable.actions) == jsonencode(["dynamodb:DescribeTable"])
    error_message = "Without a bucket only the changes."
  }
}

run "kafka" {
  command   = apply
  state_key = "kafka"

  variables {
    source_data = { msk = { cluster_arn = "arn:aws:kafka:eu-west-1:111122223333:cluster/main/abc-1", topic = "orders" } }
    network     = {}
    sink        = { collection = { arn = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123", endpoint = "https://abc123.aoss.eu-west-1.on.aws", name = "shop-search", index = "orders", public = true } }
  }

  assert {
    condition     = jsonencode(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source) == jsonencode({ kafka = { acknowledgments = true, aws = { msk = { arn = "arn:aws:kafka:eu-west-1:111122223333:cluster/main/abc-1" }, region = "eu-west-1" }, topics = [{ group_id = "shop-dev-logs", name = "orders", serde_format = "json" }] } }) && jsonencode(local.role_statements.ReadTopic.resources) == jsonencode(["arn:aws:kafka:eu-west-1:111122223333:topic/main/abc-1/orders"]) && jsonencode(local.role_statements.KeepPosition.resources) == jsonencode(["arn:aws:kafka:eu-west-1:111122223333:group/main/abc-1/shop-dev-logs"])
    error_message = "Only this topic and group."
  }

  assert {
    condition     = !can(yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.sink[0].opensearch.aws.serverless_options) && jsonencode(local.role_statements.OpenNetworkOfCollection.actions) == jsonencode(["aoss:BatchGetCollection"])
    error_message = "A public collection needs no network policy."
  }
}

run "own_definition" {
  command   = apply
  state_key = "own"

  variables {
    pipeline_name  = "own"
    source_data    = null
    sink           = null
    failed_records = null
    definition     = "version: \"2\"\nmine:\n  source:\n    http:\n      path: /x\n"
    network        = { public = true }
    access         = { ReadSecret = { actions = ["secretsmanager:GetSecretValue"], resources = ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:x"] } }
    alarms         = { create = true }
  }

  assert {
    condition     = aws_osis_pipeline.this.pipeline_configuration_body == var.definition && aws_osis_pipeline.this.pipeline_name == "own" && length(aws_osis_pipeline.this.vpc_options) == 0 && jsonencode(keys(local.role_statements)) == jsonencode(["ReadSecret"]) && jsonencode(keys(output.alarm_arns)) == jsonencode(["max_units"]) && output.ingest_urls[0] == "https://shop-dev-logs-abc.eu-west-1.osis.amazonaws.com" && length(module.pipeline_role) == 1
    error_message = "The YAML goes to AWS as it is."
  }
}

run "own_role" {
  command   = apply
  state_key = "role"

  variables {
    pipeline_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = aws_osis_pipeline.this.pipeline_role_arn == "arn:aws:iam::111122223333:role/own" && length(module.pipeline_role) == 0 && output.role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "With an own role the module makes none."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    source_data    = { http = { path = null }, otel = null, s3 = null, kinesis = null, dynamodb = null, msk = null }
    failed_records = { bucket_arn = "arn:aws:s3:::shop-failed", path = null, kms_key_arn = null }
    units          = { min = null, max = null }
    pipeline_role  = { role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    logs           = { create = null, retention_in_days = null }
    alarms         = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = yamldecode(aws_osis_pipeline.this.pipeline_configuration_body).main.source.http.path == "/ingest" && aws_osis_pipeline.this.max_units == 4 && length(output.alarm_arns) == 0
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = module.pipeline_role[0].data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    source_data = { kinesis = { stream_arn = "arn:aws-cn:kinesis:cn-north-1:111122223333:stream/orders", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    network     = {}
  }

  assert {
    condition     = local.role_statements.DecryptStream.conditions[0].values[0] == "kinesis.cn-north-1.amazonaws.com.cn"
    error_message = "The key must be used through the right service name."
  }
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "long_definition_fails" {
  command = plan

  variables {
    processors = jsonencode([{ add_entries = { value = join("", [for index in range(1000) : "aaaaaaaaaaaaaaaaaaaaaaaaa"]) } }])
  }

  expect_failures = [aws_osis_pipeline.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a_b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = "a23456789012345678901"
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "pipeline_name_fails" {
  command = plan

  variables {
    pipeline_name = "A"
  }

  expect_failures = [var.pipeline_name]
}

run "encryption_value_fails" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "source_and_definition_fails" {
  command = plan

  variables {
    definition = "a: 1"
  }

  expect_failures = [var.source_data]
}

run "source_two_fails" {
  command = plan

  variables {
    source_data = { http = {}, otel = { signal = "logs" } }
  }

  expect_failures = [var.source_data]
}

run "source_none_fails" {
  command = plan

  variables {
    source_data = {}
  }

  expect_failures = [var.source_data]
}

run "source_path_fails" {
  command = plan

  variables {
    source_data = { http = { path = "x" } }
  }

  expect_failures = [var.source_data]
}

run "source_signal_fails" {
  command = plan

  variables {
    source_data = { otel = { signal = "x" } }
  }

  expect_failures = [var.source_data]
}

run "source_queue_fails" {
  command = plan

  variables {
    source_data = { s3 = { queue = { arn = "x", url = "https://x" }, bucket_arns = ["arn:aws:s3:::abc"] } }
  }

  expect_failures = [var.source_data]
}

run "source_format_fails" {
  command = plan

  variables {
    source_data = { s3 = { queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:files", url = "https://x" }, bucket_arns = ["arn:aws:s3:::abc"], format = "x" } }
  }

  expect_failures = [var.source_data]
}

run "source_stream_fails" {
  command = plan

  variables {
    source_data = { kinesis = { stream_arn = "x" } }
  }

  expect_failures = [var.source_data]
}

run "source_table_fails" {
  command = plan

  variables {
    source_data = { dynamodb = { table_arn = "x" } }
  }

  expect_failures = [var.source_data]
}

run "source_export_fails" {
  command = plan

  variables {
    source_data = { dynamodb = { table_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders", export_bucket = { arn = "arn:aws:s3:::abc", path = "x" } } }
  }

  expect_failures = [var.source_data]
}

run "source_table_key_fails" {
  command = plan

  variables {
    source_data = { dynamodb = { table_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders", kms_key_arn = "x" } }
  }

  expect_failures = [var.source_data]
}

run "source_cluster_fails" {
  command = plan

  variables {
    source_data = { msk = { cluster_arn = "x", topic = "a" } }
  }

  expect_failures = [var.source_data]
}

run "processors_text_fails" {
  command = plan

  variables {
    processors = "x"
  }

  expect_failures = [var.processors]
}

run "processors_definition_fails" {
  command = plan

  variables {
    source_data    = null
    sink           = null
    failed_records = null
    definition     = "a: 1"
    processors     = "[{\"a\":{}}]"
  }

  expect_failures = [var.processors]
}

run "sink_missing_fails" {
  command = plan

  variables {
    sink           = null
    failed_records = null
  }

  expect_failures = [var.sink]
}

run "sink_empty_fails" {
  command = plan

  variables {
    sink           = {}
    failed_records = null
  }

  expect_failures = [var.sink]
}

run "sink_two_fails" {
  command = plan

  variables {
    sink = { domain = { arn = "arn:aws:es:eu-west-1:111122223333:domain/shop-logs", endpoint = "https://x", index = "a" }, collection = { arn = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123", endpoint = "https://x", name = "abc", index = "a" } }
  }

  expect_failures = [var.sink]
}

run "sink_collection_fails" {
  command = plan

  variables {
    sink = { collection = { arn = "x:eu-west-1:111122223333:collection/abc123", endpoint = "https://x", name = "abc", index = "a" } }
  }

  expect_failures = [var.sink]
}

run "sink_domain_fails" {
  command = plan

  variables {
    sink = { domain = { arn = "arn:aws:es:eu-west-1:111122223333:domain/shop-logs", endpoint = "x", index = "a" } }
  }

  expect_failures = [var.sink]
}

run "sink_index_fails" {
  command = plan

  variables {
    sink = { domain = { arn = "arn:aws:es:eu-west-1:111122223333:domain/shop-logs", endpoint = "https://x", index = "_a" } }
  }

  expect_failures = [var.sink]
}

run "sink_s3_fails" {
  command = plan

  variables {
    sink           = { s3 = { bucket_arn = "arn:aws:s3:::abc", seconds = 1 } }
    failed_records = null
  }

  expect_failures = [var.sink]
}

run "failed_records_missing_fails" {
  command = plan

  variables {
    failed_records = null
  }

  expect_failures = [var.failed_records]
}

run "failed_records_bucket_fails" {
  command = plan

  variables {
    failed_records = { bucket_arn = "x" }
  }

  expect_failures = [var.failed_records]
}

run "definition_yaml_fails" {
  command = plan

  variables {
    source_data    = null
    sink           = null
    failed_records = null
    definition     = "a: [1"
  }

  expect_failures = [var.definition]
}

run "access_label_fails" {
  command = plan

  variables {
    access = { "a-b" = { actions = ["s3:GetObject"], resources = ["*"] } }
  }

  expect_failures = [var.access]
}

run "access_own_role_fails" {
  command = plan

  variables {
    access        = { a = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::a/*"] } }
    pipeline_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  expect_failures = [var.access]
}

run "units_order_fails" {
  command = plan

  variables {
    units = { min = 5 }
  }

  expect_failures = [var.units]
}

run "units_high_fails" {
  command = plan

  variables {
    units = { max = 97 }
  }

  expect_failures = [var.units]
}

run "units_zero_fails" {
  command = plan

  variables {
    units = { min = 0 }
  }

  expect_failures = [var.units]
}

run "units_buffer_fails" {
  command = plan

  variables {
    persistent_buffer = true
  }

  expect_failures = [var.units]
}

run "buffer_pull_fails" {
  command = plan

  variables {
    persistent_buffer = true
    units             = { min = 2 }
    source_data       = { kinesis = { stream_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/orders" } }
  }

  expect_failures = [var.persistent_buffer]
}

run "network_missing_fails" {
  command = plan

  variables {
    network = {}
  }

  expect_failures = [var.network]
}

run "network_public_and_vpc_fails" {
  command = plan

  variables {
    network = { public = true, subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.network]
}

run "network_group_fails" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0123456789abcdef0"] }
  }

  expect_failures = [var.network]
}

run "network_id_fails" {
  command = plan

  variables {
    network = { subnet_ids = ["x"], security_group_ids = ["sg-0123456789abcdef0"] }
  }

  expect_failures = [var.network]
}

run "extra_vpcs_public_fails" {
  command = plan

  variables {
    units      = { min = 2 }
    network    = { public = true }
    extra_vpcs = { a = { subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.extra_vpcs]
}

run "extra_vpcs_id_fails" {
  command = plan

  variables {
    units      = { min = 2 }
    extra_vpcs = { a = { subnet_ids = [], security_group_ids = [] } }
  }

  expect_failures = [var.extra_vpcs]
}

run "account_id_fails" {
  command = plan

  variables {
    units               = { min = 2 }
    allowed_account_ids = ["1"]
  }

  expect_failures = [var.allowed_account_ids]
}

run "account_public_fails" {
  command = plan

  variables {
    units               = { min = 2 }
    network             = { public = true }
    allowed_account_ids = ["444455556666"]
  }

  expect_failures = [var.allowed_account_ids]
}

run "role_arn_fails" {
  command = plan

  variables {
    pipeline_role = { role = { arn = "x" } }
  }

  expect_failures = [var.pipeline_role]
}

run "role_policy_fails" {
  command = plan

  variables {
    pipeline_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.pipeline_role]
}

run "logs_days_fails" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["failed_files"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { max_units = 0 } }
  }

  expect_failures = [var.alarms]
}
