mock_provider "aws" {
  mock_resource "aws_sqs_queue" {
    defaults = {
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-orders-queue_oldest_message_age"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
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
}

variables {
  application           = "shop"
  environment           = "dev"
  name                  = "orders"
  kms_key_arn           = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_sqs_queue.this.name == "shop-dev-orders"
    error_message = "The queue name must be <application>-<environment>-<name>."
  }

  assert {
    condition = aws_sqs_queue.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-orders"
      ManagedBy   = "Terraform"
    })
    error_message = "The queue must carry exactly the four governance tags."
  }

  assert {
    condition     = aws_sqs_queue.this.fifo_queue == false
    error_message = "The queue must be a standard queue by default."
  }

  assert {
    condition     = aws_sqs_queue.this.max_message_size == 1048576
    error_message = "max_message_size must default to 1048576 (1 MiB)."
  }

  assert {
    condition = alltrue([
      aws_sqs_queue.this.visibility_timeout_seconds == 30,
      aws_sqs_queue.this.message_retention_seconds == 604800,
      aws_sqs_queue.this.delay_seconds == 0,
      aws_sqs_queue.this.receive_wait_time_seconds == 20,
      aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 300,
    ])
    error_message = "Queue defaults must be visibility 30, retention 604800, delay 0, wait 20, key reuse 300."
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == var.kms_key_arn
    error_message = "The queue must be encrypted with the caller's key."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17"
    error_message = "The queue policy must set Version 2012-10-17."
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 1
    error_message = "With no integrations the queue policy must hold only the TLS deny."
  }

  assert {
    condition = jsondecode(aws_sqs_queue_policy.this.policy).Statement[0] == {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "sqs:*"
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      Condition = {
        Bool = {
          "aws:SecureTransport" = "false"
        }
      }
    }
    error_message = "The TLS-only deny statement must be present and exact."
  }

  assert {
    condition     = aws_sqs_queue_policy.this.queue_url == aws_sqs_queue.this.url
    error_message = "The queue policy must attach to this queue."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = output.consumer_policy_json != null && length(jsondecode(output.consumer_policy_json).Statement) == 2
    error_message = "consumer_policy_json must be built even with no event_sources."
  }
}

# ---------------------------------------------------------------------------
# B2, B3 tags
# ---------------------------------------------------------------------------

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team = "payments"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Team"] == "payments" && length(aws_sqs_queue.this.tags) == 5
    error_message = "Caller tags must be kept next to the governance tags."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "caller"
      ManagedBy   = "caller"
      Application = "caller"
      Environment = "caller"
    }
  }

  assert {
    condition = aws_sqs_queue.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-orders"
      ManagedBy   = "Terraform"
    })
    error_message = "Governance tags must win over caller tags."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

# Keys starting with aws: are reserved by AWS in any casing.
run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:Team" = "orders" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------
# B4 environment label
# ---------------------------------------------------------------------------

run "environment_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_prod" {
  command = apply

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_sqs_queue.this.name == "shop-prod-orders" && aws_sqs_queue.this.tags["Environment"] == "prod"
    error_message = "prod must change only the labels."
  }

  assert {
    condition = alltrue([
      aws_sqs_queue.this.fifo_queue == false,
      aws_sqs_queue.this.max_message_size == 1048576,
      aws_sqs_queue.this.visibility_timeout_seconds == 30,
      aws_sqs_queue.this.message_retention_seconds == 604800,
      aws_sqs_queue.this.delay_seconds == 0,
      aws_sqs_queue.this.receive_wait_time_seconds == 20,
      aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 300,
      length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 1,
      jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).maxReceiveCount == 5,
    ])
    error_message = "prod must use the same settings as dev."
  }

  assert {
    condition = alltrue([
      output.consumer_policy_json == run.defaults.consumer_policy_json,
      output.kms_key_arn == run.defaults.kms_key_arn,
      output.alarm_arns == run.defaults.alarm_arns,
    ])
    error_message = "prod outputs must match dev apart from labels."
  }
}

# ---------------------------------------------------------------------------
# Identity inputs and B5 long names (no truncation rule for SQS, so V4 validates)
# ---------------------------------------------------------------------------

run "application_invalid_characters" {
  command = plan

  variables {
    application = "shop.app"
  }

  expect_failures = [var.application]
}

run "name_invalid_characters" {
  command = plan

  variables {
    name = "orders.v1"
  }

  expect_failures = [var.name]
}

run "long_name_standard_fails" {
  command = plan

  variables {
    name = join("", [for i in range(72) : "a"])
  }

  expect_failures = [var.name]
}

run "long_name_standard_boundary" {
  command = plan

  variables {
    name = join("", [for i in range(71) : "a"])
  }

  assert {
    condition     = length(aws_sqs_queue.this.name) == 80
    error_message = "An 80-character standard queue name must pass."
  }
}

run "long_name_fifo_fails" {
  command = plan

  variables {
    name                  = join("", [for i in range(67) : "a"])
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo = true
    }
  }

  expect_failures = [var.name]
}

run "long_name_fifo_boundary" {
  command = plan

  variables {
    name                  = join("", [for i in range(66) : "a"])
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo = true
    }
  }

  assert {
    condition     = length(aws_sqs_queue.this.name) == 80 && endswith(aws_sqs_queue.this.name, ".fifo")
    error_message = "A 75-character rendered FIFO name plus .fifo (80) must pass."
  }
}

# ---------------------------------------------------------------------------
# B6 KMS key (standard 03 section 3.3). A null kms_key_arn is rejected by
# nullable = false before validation runs, so expect_failures cannot catch it.
# ---------------------------------------------------------------------------

run "kms_key_empty_rejected" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_aws_managed_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/aws/sqs"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

run "kms_aws_managed_key" {
  command = plan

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

run "kms_wrong_spec" {
  command = plan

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

run "kms_wrong_usage" {
  command = plan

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

run "kms_other_account" {
  command = plan

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "other-account"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_id_form" {
  command = apply

  variables {
    kms_key_arn = "1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "A key ID must be resolved to the key ARN on the queue."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "kms_key_arn output must be the key ARN read back from the key."
  }
}

# ---------------------------------------------------------------------------
# B7 integration contracts
# ---------------------------------------------------------------------------

run "producers_wrong_type" {
  command = plan

  variables {
    producers = {
      orders = "arn:aws:sqs:us-east-1:111122223333:shop-dev-other"
    }
  }

  expect_failures = [var.producers]
}

run "producers_lambda_rejected" {
  command = plan

  variables {
    producers = {
      worker = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-worker"
    }
  }

  expect_failures = [var.producers]
}

run "producers_key_invalid" {
  command = plan

  variables {
    producers = {
      "orders-topic" = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    }
  }

  expect_failures = [var.producers]
}

run "event_sources_wrong_type" {
  command = plan

  variables {
    event_sources = {
      worker = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    }
  }

  expect_failures = [var.event_sources]
}

run "event_sources_key_invalid" {
  command = plan

  variables {
    event_sources = {
      "worker_1" = "arn:aws:iam::111122223333:role/shop-dev-worker"
    }
  }

  expect_failures = [var.event_sources]
}

run "event_sources_too_many" {
  command = plan

  variables {
    event_sources = { for i in range(51) : "w${i}" => "arn:aws:iam::111122223333:role/shop-dev-worker-${i}" }
  }

  # The policy-wide total on producers is skipped while event_sources itself is invalid.
  expect_failures = [var.event_sources]
}

run "dlq_wrong_type" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders-dlq"
  }

  expect_failures = [var.dead_letter_queue_arn]
}

run "policy_has_no_wildcards" {
  command = apply

  variables {
    producers = {
      orders   = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      uploads  = "arn:aws:s3:::shop-dev-uploads"
      schedule = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-schedule"
      api      = "arn:aws:iam::111122223333:role/shop-dev-api"
    }
    event_sources = {
      worker = "arn:aws:iam::111122223333:role/shop-dev-worker"
    }
    queue_policy_statements = {
      AllowAuditRead = {
        actions = ["sqs:GetQueueAttributes"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
      }
    }
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
      statement.Sid == "DenyInsecureTransport" || alltrue([
        !contains(flatten([statement.Action]), "*"),
        !contains(flatten([statement.Action]), "sqs:*"),
        statement.Resource != "*",
        statement.Principal != "*",
      ])
    ])
    error_message = "Only the TLS deny may use a * principal or action."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(output.consumer_policy_json).Statement :
      !contains(flatten([statement.Action]), "*") && statement.Resource != "*"
    ])
    error_message = "consumer_policy_json must hold no * action or resource."
  }
}

# ---------------------------------------------------------------------------
# B8 alarms
# ---------------------------------------------------------------------------

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["queue_oldest_message_age"]
    error_message = "create = true must yield exactly queue_oldest_message_age."
  }

  assert {
    condition = alltrue([
      local.alarms.queue_oldest_message_age.namespace == "AWS/SQS",
      local.alarms.queue_oldest_message_age.metric_name == "ApproximateAgeOfOldestMessage",
      local.alarms.queue_oldest_message_age.dimensions.QueueName == "shop-dev-orders",
      local.alarms.queue_oldest_message_age.statistic == "Maximum",
      local.alarms.queue_oldest_message_age.period == 300,
      local.alarms.queue_oldest_message_age.evaluation_periods == 1,
      local.alarms.queue_oldest_message_age.comparison_operator == "GreaterThanOrEqualToThreshold",
      local.alarms.queue_oldest_message_age.threshold == 302400,
      local.alarms.queue_oldest_message_age.treat_missing_data == "notBreaching",
    ])
    error_message = "queue_oldest_message_age must use the documented metric, settings and half-retention threshold."
  }
}

run "alarms_threshold_follows_retention" {
  command = apply

  variables {
    queue = {
      message_retention_seconds = 86401
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = local.alarms.queue_oldest_message_age.threshold == 43200
    error_message = "The default threshold must be floor(message_retention_seconds / 2)."
  }
}

run "alarms_threshold_override" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      thresholds = {
        queue_oldest_message_age = 600
      }
    }
  }

  assert {
    condition     = local.alarms.queue_oldest_message_age.threshold == 600
    error_message = "A caller threshold must override the default."
  }
}

run "alarms_disabled_key" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["queue_oldest_message_age"]
    }
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "A disabled key must not create its alarm."
  }
}

run "alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["dlq_visible_messages"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold_key" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        queue_depth = 10
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_not_positive" {
  command = plan

  variables {
    alarms = {
      create = true
      thresholds = {
        queue_oldest_message_age = 0
      }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_topic_wrong_type" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  expect_failures = [var.alarms]
}

run "alarm_warning" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarm_notifications]
}

# ---------------------------------------------------------------------------
# Redrive and dead_letter_queue_arn
# ---------------------------------------------------------------------------

run "redrive" {
  command = apply

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).deadLetterTargetArn == var.dead_letter_queue_arn
    error_message = "deadLetterTargetArn must equal dead_letter_queue_arn."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).maxReceiveCount == 5
    error_message = "maxReceiveCount must default to the number 5, not a string."
  }

  assert {
    condition     = aws_sqs_queue_redrive_policy.this.queue_url == aws_sqs_queue.this.url
    error_message = "The redrive policy must attach to this queue."
  }
}

run "max_receive_count_zero" {
  command = plan

  variables {
    max_receive_count = 0
  }

  expect_failures = [var.max_receive_count]
}

run "max_receive_count_too_high" {
  command = plan

  variables {
    max_receive_count = 1001
  }

  expect_failures = [var.max_receive_count]
}

run "max_receive_count_not_integer" {
  command = plan

  variables {
    max_receive_count = 2.5
  }

  expect_failures = [var.max_receive_count]
}

run "max_receive_count_one" {
  command = plan

  variables {
    max_receive_count = 1
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).maxReceiveCount == 1
    error_message = "max_receive_count 1 must pass."
  }
}

run "max_receive_count_thousand" {
  command = plan

  variables {
    max_receive_count = 1000
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this.redrive_policy).maxReceiveCount == 1000
    error_message = "max_receive_count 1000 must pass."
  }
}

run "dlq_arn_malformed" {
  command = plan

  variables {
    dead_letter_queue_arn = "shop-dev-orders-dlq"
  }

  expect_failures = [var.dead_letter_queue_arn]
}

run "dlq_arn_name_over_80_with_fifo" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(76) : "d"])}.fifo"
    queue = {
      fifo = true
    }
  }

  expect_failures = [var.dead_letter_queue_arn]
}

run "dlq_arn_name_80_with_fifo" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(75) : "d"])}.fifo"
    queue = {
      fifo = true
    }
  }

  assert {
    condition     = length(split(":", var.dead_letter_queue_arn)[5]) == 80
    error_message = "A 75-character name plus .fifo (80 characters) must pass."
  }
}

run "dlq_fifo_for_standard_queue" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
  }

  expect_failures = [var.dead_letter_queue_arn]
}

run "dlq_standard_for_fifo_queue" {
  command = plan

  variables {
    queue = {
      fifo = true
    }
  }

  expect_failures = [var.dead_letter_queue_arn]
}

run "dlq_other_region" {
  command   = apply
  state_key = "dlq_other_region"

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:eu-west-1:111122223333:shop-dev-orders-dlq"
  }

  expect_failures = [aws_sqs_queue_redrive_policy.this]
}

# Same Region, another account: 000000000000 is the AWS documentation placeholder for a second
# account. The precondition compares the account field as well as the Region.
run "dlq_other_account" {
  command   = apply
  state_key = "dlq_other_account"

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:000000000000:shop-dev-orders-dlq"
  }

  expect_failures = [aws_sqs_queue_redrive_policy.this]
}

# ---------------------------------------------------------------------------
# Outputs and no DLQ resources
# ---------------------------------------------------------------------------

run "outputs" {
  command = plan

  assert {
    condition     = toset(keys(run.defaults)) == toset(["id", "arn", "name", "url", "kms_key_arn", "consumer_policy_json", "alarm_arns"])
    error_message = "Only id, arn, name, url, kms_key_arn, consumer_policy_json and alarm_arns may be exported (no dlq_arn or dlq_url)."
  }

  assert {
    condition     = run.defaults.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn output must equal the caller's key."
  }

  assert {
    condition = alltrue([
      run.defaults.id == "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders",
      run.defaults.url == "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders",
      run.defaults.arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders",
      run.defaults.name == "shop-dev-orders",
    ])
    error_message = "id, url, arn and name must come from the queue."
  }
}

# ---------------------------------------------------------------------------
# FIFO
# ---------------------------------------------------------------------------

run "fifo_names" {
  command = apply

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo                        = true
      content_based_deduplication = true
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.name == "shop-dev-orders.fifo" && output.name == "shop-dev-orders.fifo"
    error_message = "A FIFO queue name must be <rendered>.fifo."
  }

  assert {
    condition     = aws_sqs_queue.this.fifo_queue && aws_sqs_queue.this.content_based_deduplication
    error_message = "fifo_queue and content_based_deduplication must be set."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Name"] == "shop-dev-orders"
    error_message = "The Name tag must omit .fifo."
  }

  assert {
    condition     = local.alarms.queue_oldest_message_age.dimensions["QueueName"] == aws_sqs_queue.this.name
    error_message = "The alarm dimension QueueName must equal the queue name, including .fifo."
  }
}

run "fifo_high_throughput" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo                  = true
      deduplication_scope   = "messageGroup"
      fifo_throughput_limit = "perMessageGroupId"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.deduplication_scope == "messageGroup" && aws_sqs_queue.this.fifo_throughput_limit == "perMessageGroupId"
    error_message = "High-throughput FIFO settings must pass through."
  }
}

run "fifo_v1_content_dedup_on_standard" {
  command = plan

  variables {
    queue = {
      content_based_deduplication = true
    }
  }

  expect_failures = [var.queue]
}

run "fifo_v2_dedup_scope_on_standard" {
  command = plan

  variables {
    queue = {
      deduplication_scope = "queue"
    }
  }

  expect_failures = [var.queue]
}

run "fifo_v2_throughput_limit_on_standard" {
  command = plan

  variables {
    queue = {
      fifo_throughput_limit = "perQueue"
    }
  }

  expect_failures = [var.queue]
}

run "fifo_v3_per_group_limit_needs_group_scope" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo                  = true
      deduplication_scope   = "queue"
      fifo_throughput_limit = "perMessageGroupId"
    }
  }

  expect_failures = [var.queue]
}

run "fifo_dedup_scope_invalid" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo                = true
      deduplication_scope = "group"
    }
  }

  expect_failures = [var.queue]
}

run "fifo_throughput_limit_invalid" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo                  = true
      fifo_throughput_limit = "perGroup"
    }
  }

  expect_failures = [var.queue]
}

# ---------------------------------------------------------------------------
# S3 producers (V5, V6)
# ---------------------------------------------------------------------------

run "s3_producer_fifo_rejected" {
  command = plan

  variables {
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq.fifo"
    queue = {
      fifo = true
    }
    producers = {
      uploads = "arn:aws:s3:::shop-dev-uploads"
    }
  }

  expect_failures = [var.producers]
}

run "s3_producer_default_size" {
  command = plan

  variables {
    producers = {
      uploads = "arn:aws:s3:::shop-dev-uploads"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.max_message_size == 1048576
    error_message = "An S3 producer must pass with the default max_message_size."
  }
}

run "s3_producer_small_message_size" {
  command = plan

  variables {
    queue = {
      max_message_size = 65535
    }
    producers = {
      uploads = "arn:aws:s3:::shop-dev-uploads"
    }
  }

  expect_failures = [var.producers]
}

# ---------------------------------------------------------------------------
# Producer policy (V8 budget)
# ---------------------------------------------------------------------------

run "producer_policy" {
  command = apply

  variables {
    producers = {
      orders   = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      uploads  = "arn:aws:s3:::shop-dev-uploads"
      schedule = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-schedule"
      api      = "arn:aws:iam::111122223333:role/shop-dev-api"
    }
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17"
    error_message = "The queue policy must set Version 2012-10-17."
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 5
    error_message = "Four producers must add four statements to the TLS deny."
  }

  assert {
    condition = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "Producerorders"][0] == {
      Sid       = "Producerorders"
      Effect    = "Allow"
      Principal = { Service = "sns.amazonaws.com" }
      Action    = ["sqs:SendMessage"]
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      Condition = {
        ArnEquals    = { "aws:SourceArn" = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    }
    error_message = "The SNS producer statement must be exact."
  }

  assert {
    condition = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "Produceruploads"][0] == {
      Sid       = "Produceruploads"
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = ["sqs:SendMessage"]
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      Condition = {
        ArnLike      = { "aws:SourceArn" = "arn:aws:s3:::shop-dev-uploads" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    }
    error_message = "The S3 producer statement must be exact."
  }

  assert {
    condition = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "Producerschedule"][0] == {
      Sid       = "Producerschedule"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
      Action    = ["sqs:SendMessage"]
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      Condition = {
        ArnEquals    = { "aws:SourceArn" = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-schedule" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    }
    error_message = "The EventBridge producer statement must be exact."
  }

  assert {
    condition = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "Producerapi"][0] == {
      Sid       = "Producerapi"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::111122223333:role/shop-dev-api" }
      Action    = ["sqs:SendMessage"]
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
    }
    error_message = "The IAM role producer statement must be exact, with no condition."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[0].Sid == "DenyInsecureTransport"
    error_message = "The TLS deny must stay first."
  }
}

run "producer_statement_budget" {
  command = plan

  variables {
    producers = { for i in range(20) : "p${i}" => "arn:aws:iam::111122223333:role/shop-dev-producer-${i}" }
  }

  expect_failures = [var.producers]
}

run "producer_statement_budget_boundary" {
  command = plan

  variables {
    producers = { for i in range(19) : "p${i}" => "arn:aws:iam::111122223333:role/shop-dev-producer-${i}" }
  }

  assert {
    condition     = length(var.producers) == 19
    error_message = "19 producers plus the TLS deny (20 statements) must pass."
  }
}

# Principals and conditions are counted per queue policy, across all statements (AWS General
# Reference, SQS quotas). The TLS deny counts one principal and one condition.
run "policy_principals_total_fails" {
  command = plan

  variables {
    producers     = { for i in range(10) : "p${i}" => "arn:aws:iam::111122223333:role/shop-dev-producer-${i}" }
    event_sources = { for i in range(20) : "w${i}" => "arn:aws:iam::111122223333:role/shop-dev-worker-${i}" }
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = [for i in range(20) : "arn:aws:iam::111122223333:role/shop-dev-audit-${i}"] }]
      }
    }
  }

  # 1 + 10 + 20 + 20 = 51 principals, each statement within its own limit.
  expect_failures = [var.producers]
}

run "policy_principals_total_boundary" {
  command = apply

  variables {
    producers     = { for i in range(10) : "p${i}" => "arn:aws:iam::111122223333:role/shop-dev-producer-${i}" }
    event_sources = { for i in range(20) : "w${i}" => "arn:aws:iam::111122223333:role/shop-dev-worker-${i}" }
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = [for i in range(19) : "arn:aws:iam::111122223333:role/shop-dev-audit-${i}"] }]
      }
    }
  }

  assert {
    condition     = length(flatten([for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : try(flatten(values(statement.Principal)), [statement.Principal])])) == 50
    error_message = "1 + 10 + 20 + 19 = 50 principals must pass, and the rendered policy must name exactly 50."
  }
}

run "policy_conditions_total_fails" {
  command = plan

  variables {
    producers = {
      for i in range(5) : "t${i}" => "arn:aws:sns:us-east-1:111122223333:shop-dev-topic-${i}"
    }
  }

  # 1 + 5 * 2 = 11 conditions.
  expect_failures = [var.producers]
}

run "policy_conditions_total_with_statements_fails" {
  command = plan

  variables {
    producers = {
      topic = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    }
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
        conditions = [
          for i in range(8) : {
            test     = "StringEquals"
            variable = "aws:PrincipalTag/key${i}"
            values   = ["value"]
          }
        ]
      }
    }
  }

  # 1 + 2 + 8 = 11 conditions; the statement alone is within its own limit.
  expect_failures = [var.producers]
}

run "policy_conditions_total_boundary" {
  command = apply

  variables {
    producers = {
      topic    = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      uploads  = "arn:aws:s3:::shop-dev-uploads"
      schedule = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-schedule"
      audit    = "arn:aws:sns:us-east-1:111122223333:shop-dev-audit"
      api      = "arn:aws:iam::111122223333:role/shop-dev-api"
    }
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:PrincipalOrgID"
            values   = ["o-exampleorgid"]
          },
        ]
      }
    }
  }

  assert {
    condition = sum([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement :
      length(flatten([for test, block in try(statement.Condition, {}) : keys(block)]))
    ]) == 10
    error_message = "1 + 4 * 2 + 0 + 1 = 10 conditions must pass, and the rendered policy must hold exactly 10 condition keys."
  }
}

# ---------------------------------------------------------------------------
# Consumer policy (section 5.2)
# ---------------------------------------------------------------------------

run "consumer_policy" {
  command = apply

  variables {
    event_sources = {
      worker   = "arn:aws:iam::111122223333:role/shop-dev-worker"
      reporter = "arn:aws:iam::111122223333:role/shop-dev-reporter"
    }
  }

  assert {
    condition = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ConsumerRoles"][0] == {
      Sid    = "ConsumerRoles"
      Effect = "Allow"
      Principal = {
        AWS = [
          "arn:aws:iam::111122223333:role/shop-dev-reporter",
          "arn:aws:iam::111122223333:role/shop-dev-worker",
        ]
      }
      Action = [
        "sqs:ChangeMessageVisibility",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes",
        "sqs:ReceiveMessage",
      ]
      Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
    }
    error_message = "ConsumerRoles must name every role with the four consumer actions on the queue."
  }

  assert {
    condition = jsondecode(output.consumer_policy_json) == {
      Version = "2012-10-17"
      Statement = [
        {
          Sid    = "ConsumeQueueMessages"
          Effect = "Allow"
          Action = [
            "sqs:ChangeMessageVisibility",
            "sqs:DeleteMessage",
            "sqs:GetQueueAttributes",
            "sqs:ReceiveMessage",
          ]
          Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
        },
        {
          Sid      = "DecryptQueueMessages"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
        },
      ]
    }
    error_message = "consumer_policy_json must grant the four consumer actions on the queue and kms:Decrypt on the key."
  }
}

# ---------------------------------------------------------------------------
# queue_policy_statements
# ---------------------------------------------------------------------------

run "custom_statement" {
  command = apply

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions = ["sqs:GetQueueAttributes"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"]
          },
        ]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:PrincipalOrgID"
            values   = ["o-exampleorgid"]
          },
        ]
      }
    }
  }

  assert {
    condition = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "AllowAuditRead"][0] == {
      Sid       = "AllowAuditRead"
      Effect    = "Allow"
      Principal = { AWS = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }
      Action    = ["sqs:GetQueueAttributes"]
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
      Condition = {
        StringEquals = { "aws:PrincipalOrgID" = ["o-exampleorgid"] }
      }
    }
    error_message = "A caller statement must render with its effect, principals, actions and conditions."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[0].Sid == "DenyInsecureTransport"
    error_message = "The TLS deny must stay in place next to caller statements."
  }
}

run "custom_reserved_tls_key" {
  command = plan

  variables {
    queue_policy_statements = {
      DenyInsecureTransport = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_reserved_consumer_key" {
  command = plan

  variables {
    queue_policy_statements = {
      ConsumerRoles = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_reserved_producer_prefix" {
  command = plan

  variables {
    queue_policy_statements = {
      ProducerExtra = {
        actions    = ["sqs:SendMessage"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_key_invalid" {
  command = plan

  variables {
    queue_policy_statements = {
      "allow-audit" = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_effect_invalid" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        effect     = "Permit"
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_star_principal" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAnyone = {
        actions    = ["sqs:SendMessage"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_principal_type_invalid" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "Account", identifiers = ["111122223333"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_no_principals" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = []
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_too_many_principals" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions = ["sqs:GetQueueAttributes"]
        principals = [
          {
            type        = "AWS"
            identifiers = [for i in range(51) : "arn:aws:iam::111122223333:role/shop-dev-audit-${i}"]
          },
        ]
      }
    }
  }

  # The policy-wide total on producers is skipped while queue_policy_statements itself is invalid.
  expect_failures = [var.queue_policy_statements]
}

run "custom_star_action" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["*"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_sqs_star_action" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:*"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_partial_wildcard_action" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:Send*"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_no_actions" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = []
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_too_many_actions" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions = [
          "sqs:GetQueueAttributes",
          "sqs:GetQueueUrl",
          "sqs:ListDeadLetterSourceQueues",
          "sqs:ListQueueTags",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:ChangeMessageVisibility",
          "sqs:SendMessage",
        ]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "custom_too_many_conditions" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
        conditions = [
          for i in range(11) : {
            test     = "StringEquals"
            variable = "aws:PrincipalTag/key${i}"
            values   = ["value"]
          }
        ]
      }
    }
  }

  # The policy-wide total on producers is skipped while queue_policy_statements itself is invalid.
  expect_failures = [var.queue_policy_statements]
}

run "custom_duplicate_condition" {
  command = plan

  variables {
    queue_policy_statements = {
      AllowAuditRead = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-audit"] }]
        conditions = [
          {
            test     = "StringEquals"
            variable = "aws:PrincipalOrgID"
            values   = ["o-exampleorgid"]
          },
          {
            test     = "StringEquals"
            variable = "aws:PrincipalOrgID"
            values   = ["o-otherorgid"]
          },
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "policy_size_limit" {
  command   = apply
  state_key = "policy_size_limit"

  # 45 principals stay inside the 50-principal total; long role paths push the JSON past 8192 bytes.
  variables {
    queue_policy_statements = {
      AllowRead = {
        actions = ["sqs:GetQueueAttributes"]
        principals = [
          {
            type        = "AWS"
            identifiers = [for i in range(45) : "arn:aws:iam::111122223333:role/${join("", [for j in range(150) : "p"])}/shop-dev-reader-${i}"]
          },
        ]
      }
    }
  }

  expect_failures = [aws_sqs_queue_policy.this]
}

# ---------------------------------------------------------------------------
# Ranges (queue object)
# ---------------------------------------------------------------------------

run "range_visibility_too_high" {
  command = plan

  variables {
    queue = {
      visibility_timeout_seconds = 43201
    }
  }

  expect_failures = [var.queue]
}

run "range_visibility_not_integer" {
  command = plan

  variables {
    queue = {
      visibility_timeout_seconds = 30.5
    }
  }

  expect_failures = [var.queue]
}

run "range_retention_too_low" {
  command = plan

  variables {
    queue = {
      message_retention_seconds = 59
    }
  }

  expect_failures = [var.queue]
}

run "range_retention_too_high" {
  command = plan

  variables {
    queue = {
      message_retention_seconds = 1209601
    }
  }

  expect_failures = [var.queue]
}

run "range_delay_too_high" {
  command = plan

  variables {
    queue = {
      delay_seconds = 901
    }
  }

  expect_failures = [var.queue]
}

run "range_message_size_too_low" {
  command = plan

  variables {
    queue = {
      max_message_size = 1023
    }
  }

  expect_failures = [var.queue]
}

run "range_message_size_too_high" {
  command = plan

  variables {
    queue = {
      max_message_size = 1048577
    }
  }

  expect_failures = [var.queue]
}

run "range_wait_time_too_high" {
  command = plan

  variables {
    queue = {
      receive_wait_time_seconds = 21
    }
  }

  expect_failures = [var.queue]
}

run "range_key_reuse_too_low" {
  command = plan

  variables {
    queue = {
      kms_data_key_reuse_period_seconds = 59
    }
  }

  expect_failures = [var.queue]
}

run "range_key_reuse_too_high" {
  command = plan

  variables {
    queue = {
      kms_data_key_reuse_period_seconds = 86401
    }
  }

  expect_failures = [var.queue]
}

run "range_settings_pass_through" {
  command = plan

  variables {
    queue = {
      visibility_timeout_seconds        = 43200
      message_retention_seconds         = 1209600
      delay_seconds                     = 900
      max_message_size                  = 1024
      receive_wait_time_seconds         = 0
      kms_data_key_reuse_period_seconds = 86400
    }
  }

  assert {
    condition = alltrue([
      aws_sqs_queue.this.visibility_timeout_seconds == 43200,
      aws_sqs_queue.this.message_retention_seconds == 1209600,
      aws_sqs_queue.this.delay_seconds == 900,
      aws_sqs_queue.this.max_message_size == 1024,
      aws_sqs_queue.this.receive_wait_time_seconds == 0,
      aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 86400,
    ])
    error_message = "Boundary values must pass through to the queue."
  }
}
