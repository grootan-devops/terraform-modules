variables {
  application  = "shop"
  environment  = "dev"
  name         = "orders"
  kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
  target       = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" }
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_resource "aws_pipes_pipe" {
    defaults = { id = "shop-dev-orders", arn = "arn:aws:pipes:us-east-1:111122223333:pipe/shop-dev-orders" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_pipes_pipe.this.name == "shop-dev-orders" && aws_pipes_pipe.this.source == "arn:aws:sqs:us-east-1:111122223333:orders" && aws_pipes_pipe.this.target == "arn:aws:lambda:us-east-1:111122223333:function:orders" && aws_pipes_pipe.this.desired_state == "RUNNING" && aws_pipes_pipe.this.kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_pipes_pipe.this.role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_pipes_pipe.this.enrichment == null && length(aws_pipes_pipe.this.enrichment_parameters) == 0
    error_message = "The pipe must run from the source to the target with your key."
  }

  assert {
    condition     = aws_pipes_pipe.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The pipe must have the governance tags."
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10 && aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].maximum_batching_window_in_seconds == 0 && length(aws_pipes_pipe.this.source_parameters[0].filter_criteria) == 0 && aws_pipes_pipe.this.target_parameters[0].lambda_function_parameters[0].invocation_type == "REQUEST_RESPONSE" && aws_pipes_pipe.this.target_parameters[0].input_template == null
    error_message = "A queue gives 10 messages at a time, and the pipe waits for the function."
  }

  assert {
    condition     = aws_pipes_pipe.this.log_configuration[0].level == "OFF" && length(aws_pipes_pipe.this.log_configuration[0].cloudwatch_logs_log_destination) == 0 && length(module.log_group) == 0 && length(output.alarm_arns) == 0
    error_message = "Logs and alarms must be off."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use the queue, the function and the key."
  }

  assert {
    condition     = output.id == "shop-dev-orders" && output.arn == "arn:aws:pipes:us-east-1:111122223333:pipe/shop-dev-orders" && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The outputs must name the pipe."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    description              = null
    encryption               = null
    paused                   = null
    enrichment               = null
    connected_kms_key_arns   = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    pipe_logs                = null
    alarms                   = null
  }

  assert {
    condition     = aws_pipes_pipe.this.desired_state == "RUNNING" && length(module.pipe_role) == 1 && length(module.log_group) == 0
    error_message = "null must be the same as not set."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_pipes_pipe.this.name == "shop-staging-orders" && aws_pipes_pipe.this.log_configuration[0].level == "OFF"
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_pipes_pipe.this.name == "shop-prod-orders" && aws_pipes_pipe.this.log_configuration[0].level == "OFF"
    error_message = "The environment must only change the name."
  }
}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    description = "Orders to billing."
    paused      = true
    tags        = { Team = "orders", Environment = "wrong" }
  }

  assert {
    condition     = aws_pipes_pipe.this.description == "Orders to billing." && aws_pipes_pipe.this.desired_state == "STOPPED" && aws_pipes_pipe.this.tags["Team"] == "orders" && aws_pipes_pipe.this.tags["Environment"] == "dev"
    error_message = "Description, state and tags must reach the pipe."
  }
}

run "settings_off" {
  command   = apply
  state_key = "settings"

  assert {
    condition     = aws_pipes_pipe.this.desired_state == "RUNNING"
    error_message = "The pipe must run again."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_pipes_pipe.this.kms_key_identifier == null && length(data.aws_kms_key.this) == 0
    error_message = "aws_key uses the key of AWS."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "Without a key of yours there is no right on a key."
  }
}

run "queue_fields" {
  command   = apply
  state_key = "filters"

  variables {
    event_source           = { arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo", batch_size = 5, batch_window_seconds = 300, filters = [jsonencode({ body = { kind = ["order"] } }), jsonencode({ body = { kind = ["return"] } })] }
    connected_kms_key_arns = { queue = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4222-8111-111111111111" }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 5 && aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].maximum_batching_window_in_seconds == 300 && aws_pipes_pipe.this.source_parameters[0].filter_criteria[0].filter[*].pattern == tolist(["{\"body\":{\"kind\":[\"order\"]}}", "{\"body\":{\"kind\":[\"return\"]}}"])
    error_message = "Batch, window and filters must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4222-8111-111111111111") = ["kms:Decrypt", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders.fifo") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may use the key of the queue."
  }
}

run "queue_fields_off" {
  command   = apply
  state_key = "filters"

  assert {
    condition     = length(aws_pipes_pipe.this.source_parameters[0].filter_criteria) == 0 && aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The filters go."
  }
}

run "kinesis" {
  command   = apply
  state_key = "kinesis"

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", batch_size = 10000, stream = { starting_position = "AT_TIMESTAMP", starting_timestamp = "2026-12-24T00:00:00Z", retry = { max_attempts = 10, max_age_seconds = 604800 }, split_failed_batches = true, parallel_batches = 10, dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-failed" } } }
  }

  assert {
    condition     = jsonencode(aws_pipes_pipe.this.source_parameters[0].kinesis_stream_parameters) == jsonencode([{ batch_size = 10000, dead_letter_config = [{ arn = "arn:aws:sqs:us-east-1:111122223333:orders-failed" }], maximum_batching_window_in_seconds = 0, maximum_record_age_in_seconds = 604800, maximum_retry_attempts = 10, on_partial_batch_item_failure = "AUTOMATIC_BISECT", parallelization_factor = 10, starting_position = "AT_TIMESTAMP", starting_position_timestamp = "2026-12-24T00:00:00Z" }])
    error_message = "Every field of a Kinesis source must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["kinesis:ListStreams"], jsonencode("arn:aws:kinesis:us-east-1:111122223333:stream/orders") = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"], jsonencode("arn:aws:kinesis:us-east-1:111122223333:stream/orders/consumer/*") = ["kinesis:SubscribeToShard"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders-failed") = ["sqs:SendMessage"] })
    error_message = "The role may read the stream and write failed records."
  }
}

run "kinesis_defaults" {
  command   = apply
  state_key = "kinesis"

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = {} }
  }

  assert {
    condition     = jsonencode(aws_pipes_pipe.this.source_parameters[0].kinesis_stream_parameters) == jsonencode([{ batch_size = 100, dead_letter_config = [], maximum_batching_window_in_seconds = 0, maximum_record_age_in_seconds = -1, maximum_retry_attempts = -1, on_partial_batch_item_failure = null, parallelization_factor = 1, starting_position = "TRIM_HORIZON", starting_position_timestamp = null }])
    error_message = "stream = {} must read from the oldest record."
  }
}

run "dynamodb" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026-12-24T00:00:00.000", stream = { starting_position = "LATEST", retry = { max_attempts = 1, max_age_seconds = 60 }, split_failed_batches = true, parallel_batches = 2, dead_letter_queue = { arn = "arn:aws:sns:us-east-1:111122223333:failed" } } }
    target       = { arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
  }

  assert {
    condition     = jsonencode(aws_pipes_pipe.this.source_parameters[0].dynamodb_stream_parameters) == jsonencode([{ batch_size = 10, dead_letter_config = [{ arn = "arn:aws:sns:us-east-1:111122223333:failed" }], maximum_batching_window_in_seconds = 0, maximum_record_age_in_seconds = 60, maximum_retry_attempts = 1, on_partial_batch_item_failure = "AUTOMATIC_BISECT", parallelization_factor = 2, starting_position = "LATEST" }]) && length(aws_pipes_pipe.this.target_parameters) == 0
    error_message = "Every field of a DynamoDB source must reach the pipe, and a queue takes 10 at a time."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["dynamodb:ListStreams"], jsonencode("arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026-12-24T00:00:00.000") = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sns:us-east-1:111122223333:failed") = ["sns:Publish"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:SendMessage"] })
    error_message = "The role may read the stream and publish failed records."
  }
}

run "dynamodb_defaults" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026-12-24T00:00:00.000", stream = {} }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].dynamodb_stream_parameters[0].starting_position == "TRIM_HORIZON" && length(aws_pipes_pipe.this.source_parameters[0].dynamodb_stream_parameters[0].dead_letter_config) == 0 && aws_pipes_pipe.this.source_parameters[0].dynamodb_stream_parameters[0].batch_size == 100
    error_message = "stream = {} must read from the oldest record."
  }
}

run "activemq" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111", broker = { engine = "activemq", queue = "orders" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].activemq_broker_parameters[0].queue_name == "orders" && aws_pipes_pipe.this.source_parameters[0].activemq_broker_parameters[0].batch_size == 100 && aws_pipes_pipe.this.source_parameters[0].activemq_broker_parameters[0].credentials[0].basic_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && length(aws_pipes_pipe.this.source_parameters[0].rabbitmq_broker_parameters) == 0
    error_message = "ActiveMQ needs its queue and secret."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111") = ["mq:DescribeBroker"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "The role may read the broker and the secret."
  }
}

run "rabbitmq" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111", batch_window_seconds = 5, broker = { engine = "rabbitmq", queue = "orders", virtual_host = "/shop" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].rabbitmq_broker_parameters[0].queue_name == "orders" && aws_pipes_pipe.this.source_parameters[0].rabbitmq_broker_parameters[0].virtual_host == "/shop" && aws_pipes_pipe.this.source_parameters[0].rabbitmq_broker_parameters[0].maximum_batching_window_in_seconds == 5 && aws_pipes_pipe.this.source_parameters[0].rabbitmq_broker_parameters[0].credentials[0].basic_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && length(aws_pipes_pipe.this.source_parameters[0].activemq_broker_parameters) == 0
    error_message = "RabbitMQ needs its queue, host and secret."
  }
}

run "msk_iam" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].topic_name == "orders" && aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].starting_position == "TRIM_HORIZON" && aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].consumer_group_id == null && length(aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].credentials) == 0
    error_message = "Without a login the pipe uses IAM."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs", "kafka:GetBootstrapBrokers"], jsonencode("arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1") = ["kafka-cluster:Connect", "kafka-cluster:DescribeClusterDynamicConfiguration", "kafka:DescribeClusterV2"], jsonencode("arn:aws:kafka:us-east-1:111122223333:group/orders/11111111-1111-4111-8111-111111111111-1/*") = ["kafka-cluster:AlterGroup", "kafka-cluster:DescribeGroup"], jsonencode("arn:aws:kafka:us-east-1:111122223333:topic/orders/11111111-1111-4111-8111-111111111111-1/orders") = ["kafka-cluster:DescribeTopic", "kafka-cluster:ReadData"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"] })
    error_message = "The role may read only this topic."
  }
}

run "msk_scram_512" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders", starting_position = "LATEST", consumer_group_id = "billing" }, login = { type = "scram_512", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].credentials[0].sasl_scram_512_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].starting_position == "LATEST" && aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].consumer_group_id == "billing"
    error_message = "The login must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs", "kafka:GetBootstrapBrokers"], jsonencode("arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1") = ["kafka:DescribeClusterV2"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "With a login the role reads the secret, and needs no rights on the topic."
  }
}

run "msk_mtls" {
  command = apply

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders", starting_position = "LATEST", consumer_group_id = "billing" }, login = { type = "mtls", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].credentials[0].client_certificate_tls_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].starting_position == "LATEST" && aws_pipes_pipe.this.source_parameters[0].managed_streaming_kafka_parameters[0].consumer_group_id == "billing"
    error_message = "The login must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs", "kafka:GetBootstrapBrokers"], jsonencode("arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1") = ["kafka:DescribeClusterV2"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "With a login the role reads the secret, and needs no rights on the topic."
  }
}

run "own_kafka_basic" {
  command = apply

  variables {
    event_source = { kafka = { topic = "orders", consumer_group_id = "billing", bootstrap_servers = ["a.example.com:9096", "b.example.com:9096", "c.example.com:9096"], subnet_ids = ["subnet-0a1b2c3d"], security_group_ids = ["sg-0a1b2c3d"], ca_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source == "smk://a.example.com:9096" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].additional_bootstrap_servers == toset(["b.example.com:9096", "c.example.com:9096"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].topic_name == "orders" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].consumer_group_id == "billing" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].server_root_ca_certificate == "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].subnets == toset(["subnet-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].security_groups == toset(["sg-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0].basic_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && length([for value in values(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0]) : value if value != null]) == 1
    error_message = "Every field of your own Kafka must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf") = ["secretsmanager:GetSecretValue"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "The role may read both secrets."
  }
}

run "own_kafka_scram_256" {
  command = apply

  variables {
    event_source = { kafka = { topic = "orders", consumer_group_id = "billing", bootstrap_servers = ["a.example.com:9096", "b.example.com:9096", "c.example.com:9096"], subnet_ids = ["subnet-0a1b2c3d"], security_group_ids = ["sg-0a1b2c3d"], ca_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" }, login = { type = "scram_256", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source == "smk://a.example.com:9096" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].additional_bootstrap_servers == toset(["b.example.com:9096", "c.example.com:9096"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].topic_name == "orders" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].consumer_group_id == "billing" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].server_root_ca_certificate == "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].subnets == toset(["subnet-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].security_groups == toset(["sg-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0].sasl_scram_256_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && length([for value in values(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0]) : value if value != null]) == 1
    error_message = "Every field of your own Kafka must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf") = ["secretsmanager:GetSecretValue"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "The role may read both secrets."
  }
}

run "own_kafka_scram_512" {
  command = apply

  variables {
    event_source = { kafka = { topic = "orders", consumer_group_id = "billing", bootstrap_servers = ["a.example.com:9096", "b.example.com:9096", "c.example.com:9096"], subnet_ids = ["subnet-0a1b2c3d"], security_group_ids = ["sg-0a1b2c3d"], ca_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" }, login = { type = "scram_512", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source == "smk://a.example.com:9096" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].additional_bootstrap_servers == toset(["b.example.com:9096", "c.example.com:9096"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].topic_name == "orders" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].consumer_group_id == "billing" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].server_root_ca_certificate == "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].subnets == toset(["subnet-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].security_groups == toset(["sg-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0].sasl_scram_512_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && length([for value in values(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0]) : value if value != null]) == 1
    error_message = "Every field of your own Kafka must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf") = ["secretsmanager:GetSecretValue"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "The role may read both secrets."
  }
}

run "own_kafka_mtls" {
  command = apply

  variables {
    event_source = { kafka = { topic = "orders", consumer_group_id = "billing", bootstrap_servers = ["a.example.com:9096", "b.example.com:9096", "c.example.com:9096"], subnet_ids = ["subnet-0a1b2c3d"], security_group_ids = ["sg-0a1b2c3d"], ca_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" }, login = { type = "mtls", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source == "smk://a.example.com:9096" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].additional_bootstrap_servers == toset(["b.example.com:9096", "c.example.com:9096"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].topic_name == "orders" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].consumer_group_id == "billing" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].server_root_ca_certificate == "arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf" && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].subnets == toset(["subnet-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc[0].security_groups == toset(["sg-0a1b2c3d"]) && aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0].client_certificate_tls_auth == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && length([for value in values(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials[0]) : value if value != null]) == 1
    error_message = "Every field of your own Kafka must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("*") = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:ca-AbCdEf") = ["secretsmanager:GetSecretValue"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"] })
    error_message = "The role may read both secrets."
  }
}

run "own_kafka_public" {
  command = apply

  variables {
    event_source = { kafka = { topic = "orders", bootstrap_servers = ["a.example.com:9092"] } }
  }

  assert {
    condition     = length(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].vpc) == 0 && length(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].credentials) == 0 && length(aws_pipes_pipe.this.source_parameters[0].self_managed_kafka_parameters[0].additional_bootstrap_servers) == 0
    error_message = "A public Kafka needs no network and may have no login."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:*") = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"] })
    error_message = "Without a network the role has no network rights."
  }
}

run "enrichment_function" {
  command   = apply
  state_key = "enrichment"

  variables {
    enrichment = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders:live", template = "{\"id\": <$.body.id>}" }
    target     = { arn = "arn:aws:sns:us-east-1:111122223333:orders" }
  }

  assert {
    condition     = aws_pipes_pipe.this.enrichment == "arn:aws:lambda:us-east-1:111122223333:function:orders:live" && aws_pipes_pipe.this.enrichment_parameters[0].input_template == "{\"id\": <$.body.id>}"
    error_message = "The enrichment must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders:live") = ["lambda:InvokeFunction"], jsonencode("arn:aws:sns:us-east-1:111122223333:orders") = ["sns:Publish"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may call the enrichment."
  }
}

run "enrichment_workflow" {
  command   = apply
  state_key = "enrichment"

  variables {
    enrichment = { arn = "arn:aws:states:us-east-1:111122223333:stateMachine:enrich", template = "{\"id\": <$.body.id>}" }
    target     = { arn = "arn:aws:sns:us-east-1:111122223333:orders" }
  }

  assert {
    condition     = aws_pipes_pipe.this.enrichment == "arn:aws:states:us-east-1:111122223333:stateMachine:enrich" && aws_pipes_pipe.this.enrichment_parameters[0].input_template == "{\"id\": <$.body.id>}"
    error_message = "The enrichment must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sns:us-east-1:111122223333:orders") = ["sns:Publish"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"], jsonencode("arn:aws:states:us-east-1:111122223333:stateMachine:enrich") = ["states:StartSyncExecution"] })
    error_message = "The role may call the enrichment."
  }
}

run "enrichment_gateway" {
  command   = apply
  state_key = "enrichment"

  variables {
    enrichment = { arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/GET/orders/*", template = "{\"id\": <$.body.id>}", http = { path_value = "$.body.id", headers = { X-Kind = "order" }, query = { full = "true" } } }
    target     = { arn = "arn:aws:sns:us-east-1:111122223333:orders" }
  }

  assert {
    condition     = aws_pipes_pipe.this.enrichment == "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/GET/orders/*" && aws_pipes_pipe.this.enrichment_parameters[0].input_template == "{\"id\": <$.body.id>}"
    error_message = "The enrichment must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/GET/orders/*") = ["execute-api:Invoke"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sns:us-east-1:111122223333:orders") = ["sns:Publish"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may call the enrichment."
  }

  assert {
    condition     = aws_pipes_pipe.this.enrichment_parameters[0].http_parameters[0].path_parameter_values == tolist(["$.body.id"]) && aws_pipes_pipe.this.enrichment_parameters[0].http_parameters[0].header_parameters == tomap({ X-Kind = "order" }) && aws_pipes_pipe.this.enrichment_parameters[0].http_parameters[0].query_string_parameters == tomap({ full = "true" }) && aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The request must reach the pipe, with one event at a time."
  }
}

run "enrichment_api" {
  command   = apply
  state_key = "enrichment"

  variables {
    enrichment = { arn = "arn:aws:events:us-east-1:111122223333:api-destination/crm/11111111-1111-4111-8111-111111111111", template = "{\"id\": <$.body.id>}", http = {} }
    target     = { arn = "arn:aws:sns:us-east-1:111122223333:orders" }
  }

  assert {
    condition     = aws_pipes_pipe.this.enrichment == "arn:aws:events:us-east-1:111122223333:api-destination/crm/11111111-1111-4111-8111-111111111111" && aws_pipes_pipe.this.enrichment_parameters[0].input_template == "{\"id\": <$.body.id>}"
    error_message = "The enrichment must reach the pipe."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:events:us-east-1:111122223333:api-destination/crm/11111111-1111-4111-8111-111111111111") = ["events:InvokeApiDestination"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sns:us-east-1:111122223333:orders") = ["sns:Publish"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may call the enrichment."
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1 && aws_pipes_pipe.this.enrichment_parameters[0].http_parameters[0].path_parameter_values == null
    error_message = "An API destination takes one event at a time."
  }
}

run "enrichment_off" {
  command   = apply
  state_key = "enrichment"

  assert {
    condition     = aws_pipes_pipe.this.enrichment == null && length(aws_pipes_pipe.this.enrichment_parameters) == 0
    error_message = "The enrichment goes, and the pipe stays."
  }
}

run "target_fifo_queue" {
  command = apply

  variables {
    target = { arn = "arn:aws:sqs:us-east-1:111122223333:billing.fifo", template = "<$.body>", message_group_id = "$.messageAttributes.group", message_deduplication_id = "$.messageId" }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].input_template == "<$.body>" && aws_pipes_pipe.this.target_parameters[0].sqs_queue_parameters[0].message_group_id == "$.messageAttributes.group" && aws_pipes_pipe.this.target_parameters[0].sqs_queue_parameters[0].message_deduplication_id == "$.messageId"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:billing.fifo") = ["sqs:SendMessage"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_topic" {
  command = apply

  variables {
    target = { arn = "arn:aws:sns:us-east-1:111122223333:billing" }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = length(aws_pipes_pipe.this.target_parameters) == 0
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sns:us-east-1:111122223333:billing") = ["sns:Publish"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_function_no_wait" {
  command = apply

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", wait_for_result = false }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].lambda_function_parameters[0].invocation_type == "FIRE_AND_FORGET"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:lambda:us-east-1:111122223333:function:orders") = ["lambda:InvokeFunction"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_workflow" {
  command = apply

  variables {
    target = { arn = "arn:aws:states:us-east-1:111122223333:stateMachine:billing" }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].step_function_state_machine_parameters[0].invocation_type == "FIRE_AND_FORGET"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"], jsonencode("arn:aws:states:us-east-1:111122223333:stateMachine:billing") = ["states:StartExecution"] })
    error_message = "The role may only use this target."
  }
}

run "target_express_workflow" {
  command = apply

  variables {
    target = { arn = "arn:aws:states:us-east-1:111122223333:stateMachine:billing", wait_for_result = true }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].step_function_state_machine_parameters[0].invocation_type == "REQUEST_RESPONSE"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"], jsonencode("arn:aws:states:us-east-1:111122223333:stateMachine:billing") = ["states:StartSyncExecution"] })
    error_message = "The role may only use this target."
  }
}

run "target_stream" {
  command = apply

  variables {
    target = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", partition_key = "$.messageId" }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].kinesis_stream_parameters[0].partition_key == "$.messageId"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kinesis:us-east-1:111122223333:stream/orders") = ["kinesis:PutRecords"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_firehose" {
  command = apply

  variables {
    target = { arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders" }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = length(aws_pipes_pipe.this.target_parameters) == 0
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:firehose:us-east-1:111122223333:deliverystream/orders") = ["firehose:PutRecordBatch"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_event_bus" {
  command = apply

  variables {
    target = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/orders", event = { source = "com.example.orders", detail_type = "Order", resources = ["arn:aws:s3:::orders"], time = "$.body.time" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].eventbridge_event_bus_parameters[0].source == "com.example.orders" && aws_pipes_pipe.this.target_parameters[0].eventbridge_event_bus_parameters[0].detail_type == "Order" && aws_pipes_pipe.this.target_parameters[0].eventbridge_event_bus_parameters[0].resources == toset(["arn:aws:s3:::orders"]) && aws_pipes_pipe.this.target_parameters[0].eventbridge_event_bus_parameters[0].time == "$.body.time"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:events:us-east-1:111122223333:event-bus/orders") = ["events:PutEvents"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_api_destination" {
  command = apply

  variables {
    target = { arn = "arn:aws:events:us-east-1:111122223333:api-destination/crm/11111111-1111-4111-8111-111111111111", http = { path_value = "orders", headers = { X-Kind = "order" }, query = { a = "b" } } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].http_parameters[0].path_parameter_values == tolist(["orders"]) && aws_pipes_pipe.this.target_parameters[0].http_parameters[0].header_parameters == tomap({ X-Kind = "order" }) && aws_pipes_pipe.this.target_parameters[0].http_parameters[0].query_string_parameters == tomap({ a = "b" })
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:events:us-east-1:111122223333:api-destination/crm/11111111-1111-4111-8111-111111111111") = ["events:InvokeApiDestination"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_gateway" {
  command = apply

  variables {
    target = { arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders", http = {} }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].http_parameters[0].path_parameter_values == null
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders") = ["execute-api:Invoke"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_log_group" {
  command = apply

  variables {
    target = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/orders:*", log = { stream_name = "pipe", timestamp = "$.attributes.SentTimestamp" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 10
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].cloudwatch_logs_parameters[0].log_stream_name == "pipe" && aws_pipes_pipe.this.target_parameters[0].cloudwatch_logs_parameters[0].timestamp == "$.attributes.SentTimestamp"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:logs:us-east-1:111122223333:log-group:/shop/orders:*") = ["logs:CreateLogStream", "logs:PutLogEvents"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_task" {
  command = apply

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = {
      task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report"
      role_arns           = { task = "arn:aws:iam::111122223333:role/task", execution = "arn:aws:iam::111122223333:role/execution" }
      count               = 2
      platform_version    = "LATEST"
      group               = "reports"
      execute_command     = true
      subnet_ids          = ["subnet-0a1b2c3d"]
      security_group_ids  = ["sg-0a1b2c3d"]
      public_ip           = true
      cpu                 = "512"
      memory              = "1024"
      containers          = { app = { command = ["run", "$.body.id"], environment = { MODE = "pipe" } } }
    } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].task_definition_arn == "arn:aws:ecs:us-east-1:111122223333:task-definition/report" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].task_count == 2 && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].launch_type == "FARGATE" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].platform_version == "LATEST" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].group == "reports" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].enable_execute_command && jsonencode(aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].network_configuration[0].aws_vpc_configuration) == jsonencode([{ assign_public_ip = "ENABLED", security_groups = ["sg-0a1b2c3d"], subnets = ["subnet-0a1b2c3d"] }]) && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides[0].cpu == "512" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides[0].memory == "1024" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides[0].container_override[0].name == "app" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides[0].container_override[0].command == tolist(["run", "$.body.id"]) && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides[0].container_override[0].environment[0].name == "MODE" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides[0].container_override[0].environment[0].value == "pipe"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode(local.task_statements) == jsonencode([{ Effect = "Allow", Action = ["ecs:RunTask"], Resource = ["arn:aws:ecs:us-east-1:111122223333:task-definition/report:*"], Condition = { ArnEquals = { "ecs:cluster" = "arn:aws:ecs:us-east-1:111122223333:cluster/shop" } } }, { Effect = "Allow", Action = ["iam:PassRole"], Resource = ["arn:aws:iam::111122223333:role/execution", "arn:aws:iam::111122223333:role/task"], Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } } }])
    error_message = "The role may only use this target."
  }
}

run "target_task_capacity" {
  command = apply

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report:3", capacity_providers = { FARGATE_SPOT = { weight = 3 }, FARGATE = { base = 1 } }, subnet_ids = ["subnet-0a1b2c3d"] } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].launch_type == null && length(aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].overrides) == 0 && { for provider in aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].capacity_provider_strategy : provider.capacity_provider => [provider.weight, provider.base] } == { FARGATE = [1, 1], FARGATE_SPOT = [3, 0] } && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].network_configuration[0].aws_vpc_configuration[0].assign_public_ip == "DISABLED"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode(local.task_statements) == jsonencode([{ Effect = "Allow", Action = ["ecs:RunTask"], Resource = ["arn:aws:ecs:us-east-1:111122223333:task-definition/report:3"], Condition = { ArnEquals = { "ecs:cluster" = "arn:aws:ecs:us-east-1:111122223333:cluster/shop" } } }])
    error_message = "The role may only use this target."
  }
}

run "target_task_ec2" {
  command = apply

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", launch_type = "EC2" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].launch_type == "EC2" && length(aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].network_configuration) == 0
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode(local.task_statements) == jsonencode([{ Effect = "Allow", Action = ["ecs:RunTask"], Resource = ["arn:aws:ecs:us-east-1:111122223333:task-definition/report:*"], Condition = { ArnEquals = { "ecs:cluster" = "arn:aws:ecs:us-east-1:111122223333:cluster/shop" } } }])
    error_message = "The role may only use this target."
  }
}

run "target_job" {
  command = apply

  variables {
    target = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/reports", job = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/report", name = "report", parameters = { id = "$.body.id" }, array_size = 2, attempts = 10, command = ["run"], environment = { MODE = "pipe" }, resources = { VCPU = "1", MEMORY = "2048" } } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].job_definition == "arn:aws:batch:us-east-1:111122223333:job-definition/report" && aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].job_name == "report" && aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].parameters == tomap({ id = "$.body.id" }) && aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].array_properties[0].size == 2 && aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].retry_strategy[0].attempts == 10 && aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].container_overrides[0].command == tolist(["run"]) && aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].container_overrides[0].environment[0].value == "pipe" && { for item in aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].container_overrides[0].resource_requirement : item.type => item.value } == { MEMORY = "2048", VCPU = "1" }
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:batch:us-east-1:111122223333:job-definition/report:*") = ["batch:SubmitJob"], jsonencode("arn:aws:batch:us-east-1:111122223333:job-queue/reports") = ["batch:SubmitJob"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_job_small" {
  command = apply

  variables {
    target = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/reports", job = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/report:7", name = "report" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = length(aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].array_properties) + length(aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].retry_strategy) + length(aws_pipes_pipe.this.target_parameters[0].batch_job_parameters[0].container_overrides) == 0
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:batch:us-east-1:111122223333:job-definition/report:7") = ["batch:SubmitJob"], jsonencode("arn:aws:batch:us-east-1:111122223333:job-queue/reports") = ["batch:SubmitJob"], jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_redshift" {
  command = apply

  variables {
    target = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop", sql = { database = "shop", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf", statements = ["$.body.sql"], name = "load", with_event = true } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].database == "shop" && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].secret_manager_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].sqls == toset(["$.body.sql"]) && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].statement_name == "load" && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].with_event
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:redshift:us-east-1:111122223333:cluster:shop") = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_redshift_serverless" {
  command = apply

  variables {
    target = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/11111111-1111-4111-8111-111111111111", sql = { database = "shop", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf", statements = ["$.body.sql"], name = "load", with_event = true } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].database == "shop" && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].secret_manager_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].sqls == toset(["$.body.sql"]) && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].statement_name == "load" && aws_pipes_pipe.this.target_parameters[0].redshift_data_parameters[0].with_event
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/11111111-1111-4111-8111-111111111111") = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"], jsonencode("arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf") = ["secretsmanager:GetSecretValue"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "target_sagemaker" {
  command = apply

  variables {
    target = { arn = "arn:aws:sagemaker:us-east-1:111122223333:pipeline/train", pipeline_parameters = { Input = "$.body.path" } }
  }

  assert {
    condition     = aws_pipes_pipe.this.source_parameters[0].sqs_queue_parameters[0].batch_size == 1
    error_message = "The batch must fit the target."
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].sagemaker_pipeline_parameters[0].pipeline_parameter == toset([{ name = "Input", value = "$.body.path" }]) || aws_pipes_pipe.this.target_parameters[0].sagemaker_pipeline_parameters[0].pipeline_parameter[0].value == "$.body.path"
    error_message = "Every field must reach the target."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : jsonencode(statement.Resource) => sort(statement.Action) }) == jsonencode({ jsonencode("arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111") = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], jsonencode("arn:aws:sagemaker:us-east-1:111122223333:pipeline/train") = ["sagemaker:StartPipelineExecution"], jsonencode("arn:aws:sqs:us-east-1:111122223333:orders") = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"] })
    error_message = "The role may only use this target."
  }
}

run "own_role" {
  command = apply

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/own/pipe" }
  }

  assert {
    condition     = length(module.pipe_role) == 0 && aws_pipes_pipe.this.role_arn == "arn:aws:iam::111122223333:role/own/pipe" && output.role_arn == "arn:aws:iam::111122223333:role/own/pipe"
    error_message = "With your own role the module makes none."
  }
}

run "role_settings" {
  command = apply

  variables {
    managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = length(module.pipe_role) == 1
    error_message = "A boundary and more policies must be accepted."
  }
}

run "logs" {
  command   = apply
  state_key = "logs"

  variables {
    pipe_logs = { create = true, level = "TRACE", include_execution_data = true, retention_in_days = 14 }
  }

  assert {
    condition     = aws_pipes_pipe.this.log_configuration[0].level == "TRACE" && aws_pipes_pipe.this.log_configuration[0].include_execution_data == toset(["ALL"]) && aws_pipes_pipe.this.log_configuration[0].cloudwatch_logs_log_destination[0].log_group_arn == "arn:aws:logs:us-east-1:111122223333:log-group:mocked" && length(module.log_group) == 1
    error_message = "The log must go to the log group."
  }
}

run "logs_defaults" {
  command = apply

  variables {
    pipe_logs = { create = true }
  }

  assert {
    condition     = aws_pipes_pipe.this.log_configuration[0].level == "ERROR" && aws_pipes_pipe.this.log_configuration[0].include_execution_data == null
    error_message = "Only errors, without the events."
  }
}

run "logs_off" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = aws_pipes_pipe.this.log_configuration[0].level == "OFF" && length(aws_pipes_pipe.this.log_configuration[0].cloudwatch_logs_log_destination) == 0 && length(module.log_group) == 0
    error_message = "The log goes, and the pipe stays."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["failed", "partially_failed", "throttled", "timeout"])
    error_message = "All alarms must exist."
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => alarm.metric_name } == { failed = "ExecutionFailed", partially_failed = "ExecutionPartiallyFailed", throttled = "ExecutionThrottled", timeout = "ExecutionTimeout" } && alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/EventBridge/Pipes" && alarm.dimensions == { PipeName = "shop-dev-orders" } && alarm.threshold == 0])
    error_message = "Each alarm must watch its metric of this pipe."
  }
}

run "alarms_choice" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, disabled = ["timeout", "throttled"], thresholds = { failed = 5, timeout = 1 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["failed", "partially_failed"]) && local.alarms["failed"].threshold == 5
    error_message = "disabled wins, and thresholds must reach the alarms."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && aws_pipes_pipe.this.name == "shop-dev-orders"
    error_message = "The alarms go, and the pipe stays."
  }
}

run "name_and_tags_at_limit" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    tags = { for i in range(46) : "key${i}" => "v" }
  }

  assert {
    condition     = length(aws_pipes_pipe.this.name) == 64 && length(aws_pipes_pipe.this.tags) == 50
    error_message = "64 characters and 46 tags must be accepted."
  }
}

run "china" {
  command = plan

  variables {
    role         = { arn = "arn:aws-cn:iam::111122223333:role/pipe" }
    kms_key_arn  = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    event_source = { arn = "arn:aws-cn:kinesis:cn-north-1:111122223333:stream/orders", stream = { dead_letter_queue = { arn = "arn:aws-cn:sns:cn-north-1:111122223333:failed" } } }
    target       = { arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:orders" }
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
    condition     = anytrue([for right in local.rights : right.resource == "arn:aws-cn:sns:cn-north-1:111122223333:failed" && right.actions[0] == "sns:Publish"])
    error_message = "The rights must work in another partition."
  }
}

run "application_wrong" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_wrong" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_wrong_key" {
  command = plan

  variables {
    tags = { "a!" = "v" }
  }

  expect_failures = [var.tags]
}

run "description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "description_too_long" {
  command = plan

  variables {
    description = format("%513s", "a")
  }

  expect_failures = [var.description]
}

run "encryption_off" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_check_key_state" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Disabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_check_key_manager" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_check_key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_check_aws_account_id" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "source_wrong_type" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:s3:::x" }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_table_without_stream" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders" }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_nothing" {
  command = plan

  variables {
    event_source = {}
  }

  expect_failures = [var.event_source]
}

run "source_wrong_both" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "or", bootstrap_servers = ["a.example.com:9092"] } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_filter_count" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", filters = [for i in range(6) : "{}"] }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_filter_json" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", filters = ["x"] }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_batch" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", batch_size = 0 }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_batch_high" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", batch_size = 10001 }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_window" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", batch_window_seconds = 301 }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_stream_missing" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders" }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_stream_on_queue" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", stream = {} }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_position" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { starting_position = "HORIZON" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_timestamp_missing" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { starting_position = "AT_TIMESTAMP" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_timestamp_extra" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { starting_timestamp = "2026-12-24T00:00:00Z" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_timestamp_wrong" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { starting_position = "AT_TIMESTAMP", starting_timestamp = "today" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_timestamp_dynamodb" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/orders/stream/2026-12-24T00:00:00.000", stream = { starting_position = "AT_TIMESTAMP", starting_timestamp = "2026-12-24T00:00:00Z" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_retry_zero" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { retry = { max_attempts = 0 } } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_retry_high" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { retry = { max_attempts = 10001 } } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_age" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { retry = { max_age_seconds = 59 } } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_parallel" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { parallel_batches = 11 } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_dead_letter_fifo" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", stream = { dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo" } } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_kafka_missing" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1" }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_kafka_on_queue" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", kafka = { topic = "orders" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_topic" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "a b" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_kafka_position" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders", starting_position = "AT_TIMESTAMP" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_servers_many" {
  command = plan

  variables {
    event_source = { kafka = { topic = "orders", bootstrap_servers = ["a:1", "b:1", "c:1", "d:1"] } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_server_wrong" {
  command = plan

  variables {
    event_source = { kafka = { topic = "orders", bootstrap_servers = ["a.example.com"] } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_subnet_without_group" {
  command = plan

  variables {
    event_source = { kafka = { topic = "orders", bootstrap_servers = ["a.example.com:9092"], subnet_ids = ["subnet-1a"] } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_msk_with_network" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders", subnet_ids = ["subnet-1a"], security_group_ids = ["sg-1a"] } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_ca_secret" {
  command = plan

  variables {
    event_source = { kafka = { topic = "orders", bootstrap_servers = ["a.example.com:9092"], ca_secret_arn = "x" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_broker_missing" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111", login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_broker_on_queue" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", broker = { engine = "activemq", queue = "a" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_engine" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111", broker = { engine = "ibm", queue = "a" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_virtual_host" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111", broker = { engine = "activemq", queue = "a", virtual_host = "/" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_broker_without_login" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:mq:us-east-1:111122223333:broker:orders:b-11111111-1111-4111-8111-111111111111", broker = { engine = "activemq", queue = "a" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_login_secret" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders" }, login = { type = "mtls", secret_arn = "password" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_login_type" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:kafka:us-east-1:111122223333:cluster/orders/11111111-1111-4111-8111-111111111111-1", kafka = { topic = "orders" }, login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_login_type_unknown" {
  command = plan

  variables {
    event_source = { kafka = { topic = "orders", bootstrap_servers = ["a.example.com:9092"] }, login = { type = "oauth", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "source_wrong_login_on_queue" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", login = { type = "basic", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf" } }
  }

  expect_failures = [var.event_source]
}

run "enrichment_wrong_type" {
  command = plan

  variables {
    enrichment = { arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
  }

  expect_failures = [var.enrichment]
}

run "enrichment_wrong_standard_bus" {
  command = plan

  variables {
    enrichment = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/orders" }
  }

  expect_failures = [var.enrichment]
}

run "enrichment_wrong_template" {
  command = plan

  variables {
    enrichment = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", template = "" }
  }

  expect_failures = [var.enrichment]
}

run "enrichment_wrong_http" {
  command = plan

  variables {
    enrichment = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", http = {} }
  }

  expect_failures = [var.enrichment]
}

run "target_wrong_type" {
  command = plan

  variables {
    target = { arn = "arn:aws:s3:::x" }
  }

  expect_failures = [var.target]
}

run "target_wrong_timestream" {
  command = plan

  variables {
    target = { arn = "arn:aws:timestream:us-east-1:111122223333:database/a/table/b" }
  }

  expect_failures = [var.target]
}

run "target_wrong_fifo_topic" {
  command = plan

  variables {
    target = { arn = "arn:aws:sns:us-east-1:111122223333:a.fifo" }
  }

  expect_failures = [var.target]
}

run "target_wrong_custom_event_bus" {
  command = plan

  variables {
    target = { arn = "arn:aws:events:us-east-1:111122223333:event-busv2/orders/abcdefghijklmnopqrstuvwxy" }
  }

  expect_failures = [var.target]
}

run "target_wrong_template" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", template = "" }
  }

  expect_failures = [var.target]
}

run "target_wrong_wait" {
  command = plan

  variables {
    target = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", wait_for_result = true }
  }

  expect_failures = [var.target]
}

run "target_wrong_group_missing" {
  command = plan

  variables {
    target = { arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo" }
  }

  expect_failures = [var.target]
}

run "target_wrong_group" {
  command = plan

  variables {
    target = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", message_group_id = "a" }
  }

  expect_failures = [var.target]
}

run "target_wrong_group_long" {
  command = plan

  variables {
    target = { arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo", message_group_id = format("%101s", "a") }
  }

  expect_failures = [var.target]
}

run "target_wrong_partition_missing" {
  command = plan

  variables {
    target = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders" }
  }

  expect_failures = [var.target]
}

run "target_wrong_partition" {
  command = plan

  variables {
    target = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", partition_key = "a" }
  }

  expect_failures = [var.target]
}

run "target_wrong_event" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", event = {} }
  }

  expect_failures = [var.target]
}

run "target_wrong_event_source" {
  command = plan

  variables {
    target = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/orders", event = { source = "aws.s3" } }
  }

  expect_failures = [var.target]
}

run "target_wrong_event_time" {
  command = plan

  variables {
    target = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/orders", event = { time = "now" } }
  }

  expect_failures = [var.target]
}

run "target_wrong_log" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", log = {} }
  }

  expect_failures = [var.target]
}

run "target_wrong_log_time" {
  command = plan

  variables {
    target = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/orders", log = { timestamp = "now" } }
  }

  expect_failures = [var.target]
}

run "target_wrong_http" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", http = {} }
  }

  expect_failures = [var.target]
}

run "target_wrong_http_on_bus" {
  command = plan

  variables {
    target = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/orders", http = {} }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_missing" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop" }
  }

  expect_failures = [var.target]
}

run "target_wrong_task" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-1a"] } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_definition" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "report", subnet_ids = ["subnet-1a"] } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_role" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-1a"], role_arns = { a = "x" } } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_count" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-1a"], count = 11 } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_launch" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-1a"], launch_type = "LAMBDA" } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_no_subnet" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report" } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_group_only" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", launch_type = "EC2", security_group_ids = ["sg-1a"] } }
  }

  expect_failures = [var.target]
}

run "target_wrong_task_capacity" {
  command = plan

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-1a"], capacity_providers = { A = { base = 1 }, B = { base = 1 } } } }
  }

  expect_failures = [var.target]
}

run "target_wrong_job_missing" {
  command = plan

  variables {
    target = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/reports" }
  }

  expect_failures = [var.target]
}

run "target_wrong_job" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", job = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/report", name = "a" } }
  }

  expect_failures = [var.target]
}

run "target_wrong_job_array" {
  command = plan

  variables {
    target = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/reports", job = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/report", name = "a", array_size = 1 } }
  }

  expect_failures = [var.target]
}

run "target_wrong_job_attempts" {
  command = plan

  variables {
    target = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/reports", job = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/report", name = "a", attempts = 11 } }
  }

  expect_failures = [var.target]
}

run "target_wrong_job_resource" {
  command = plan

  variables {
    target = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/reports", job = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/report", name = "a", resources = { DISK = "1" } } }
  }

  expect_failures = [var.target]
}

run "target_wrong_sql_missing" {
  command = plan

  variables {
    target = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop" }
  }

  expect_failures = [var.target]
}

run "target_wrong_sql" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", sql = { database = "a", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf", statements = ["a"] } }
  }

  expect_failures = [var.target]
}

run "target_wrong_sql_empty" {
  command = plan

  variables {
    target = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop", sql = { database = "a", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf", statements = [] } }
  }

  expect_failures = [var.target]
}

run "target_wrong_sql_secret" {
  command = plan

  variables {
    target = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop", sql = { database = "a", secret_arn = "x", statements = ["a"] } }
  }

  expect_failures = [var.target]
}

run "target_wrong_pipeline_parameters" {
  command = plan

  variables {
    target = { arn = "arn:aws:lambda:us-east-1:111122223333:function:orders", pipeline_parameters = { a = "b" } }
  }

  expect_failures = [var.target]
}

run "batch_above_target" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", batch_size = 11 }
    target       = { arn = "arn:aws:sns:us-east-1:111122223333:orders" }
  }

  expect_failures = [aws_pipes_pipe.this]
}

run "batch_above_enrichment" {
  command = plan

  variables {
    event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:orders", batch_size = 2 }
    enrichment   = { arn = "arn:aws:events:us-east-1:111122223333:api-destination/crm/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [aws_pipes_pipe.this]
}

run "bus_other_account" {
  command = plan

  variables {
    target = { arn = "arn:aws:events:us-east-1:444455556666:event-bus/orders" }
  }

  expect_failures = [aws_pipes_pipe.this]
}

run "bus_other_region" {
  command = plan

  variables {
    target = { arn = "arn:aws:events:eu-west-1:111122223333:event-bus/orders" }
  }

  expect_failures = [aws_pipes_pipe.this]
}

run "connected_key_alias" {
  command = plan

  variables {
    connected_kms_key_arns = { a = "alias/x" }
  }

  expect_failures = [var.connected_kms_key_arns]
}

run "connected_key_with_role" {
  command = plan

  variables {
    role                   = { arn = "arn:aws:iam::111122223333:role/mocked" }
    connected_kms_key_arns = { a = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.connected_kms_key_arns]
}

run "role_wrong" {
  command = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "role_with_policies" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/mocked" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/b"]
  }

  expect_failures = [var.role]
}

run "managed_policy_wrong" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "boundary_wrong" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "logs_level" {
  command = plan

  variables {
    pipe_logs = { level = "OFF" }
  }

  expect_failures = [var.pipe_logs]
}

run "logs_retention" {
  command = plan

  variables {
    pipe_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.pipe_logs]
}

run "alarms_wrong_0" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_wrong_1" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_wrong_2" {
  command = plan

  variables {
    alarms = { thresholds = { failed = -1 } }
  }

  expect_failures = [var.alarms]
}

run "target_task_tags" {
  command = apply

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-0a1b2c3d"], propagate_tags = true, managed_tags = true } }
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].propagate_tags == "TASK_DEFINITION" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].enable_ecs_managed_tags
    error_message = "The task must get its tags."
  }

  assert {
    condition     = jsonencode(local.task_statements[1]) == jsonencode({ Effect = "Allow", Action = ["ecs:TagResource"], Resource = ["arn:aws:ecs:us-east-1:111122223333:task/shop/*"], Condition = { StringEquals = { "ecs:CreateAction" = "RunTask" } } }) && length(local.task_statements) == 2
    error_message = "The role may set tags only on the tasks that it starts."
  }
}

run "target_task_without_tags" {
  command = apply

  variables {
    target = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop", task = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/report", subnet_ids = ["subnet-0a1b2c3d"] } }
  }

  assert {
    condition     = aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].propagate_tags == null && !aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].enable_ecs_managed_tags && length(local.task_statements) == 1
    error_message = "Without the fields the task gets no tags, and the role no right for them."
  }
}
