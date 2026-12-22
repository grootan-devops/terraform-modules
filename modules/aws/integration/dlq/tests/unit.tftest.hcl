mock_provider "aws" {
  mock_resource "aws_sqs_queue" {
    defaults = {
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-orders-dlq"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }
}

override_data {
  target = data.aws_kms_key.this
  values = {
    arn            = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
    key_state      = "Enabled"
    enabled        = true
    key_manager    = "CUSTOMER"
    key_spec       = "SYMMETRIC_DEFAULT"
    key_usage      = "ENCRYPT_DECRYPT"
    aws_account_id = "111122223333"
  }
}

variables {
  application       = "shop"
  environment       = "dev"
  name              = "orders"
  kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
  source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"]
}

# ---------------------------------------------------------------------------
# B1 defaults
# ---------------------------------------------------------------------------

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_sqs_queue.this.name == "shop-dev-orders-dlq"
    error_message = "The DLQ name must be <application>-<environment>-<name>-dlq."
  }

  assert {
    condition = aws_sqs_queue.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-orders-dlq"
      ManagedBy   = "Terraform"
    })
    error_message = "The DLQ must carry exactly the four governance tags with Name shop-dev-orders-dlq."
  }

  assert {
    condition     = aws_sqs_queue.this.fifo_queue == false && aws_sqs_queue.this.content_based_deduplication == false
    error_message = "The default DLQ is a standard queue without content-based deduplication."
  }

  assert {
    condition     = aws_sqs_queue.this.message_retention_seconds == 1209600
    error_message = "The default retention must be 1209600 seconds (14 days)."
  }

  assert {
    condition     = aws_sqs_queue.this.max_message_size == 1048576
    error_message = "The default max_message_size must be 1048576 bytes."
  }

  assert {
    condition     = aws_sqs_queue.this.visibility_timeout_seconds == 30 && aws_sqs_queue.this.receive_wait_time_seconds == 20 && aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 300
    error_message = "Defaults must be visibility 30, receive wait 20 and key reuse 300."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17"
    error_message = "The queue policy must set Version 2012-10-17."
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 1
    error_message = "With no producers and no statements the policy holds only the TLS deny."
  }

  assert {
    condition = jsondecode(aws_sqs_queue_policy.this.policy).Statement[0] == {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "sqs:*"
      Resource  = aws_sqs_queue.this.arn
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }
    error_message = "The TLS-only deny must be present on the queue ARN."
  }

  assert {
    condition = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy) == {
      redrivePermission = "byQueue"
      sourceQueueArns   = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"]
    }
    error_message = "The redrive allow policy must be byQueue with the source queue ARN."
  }

  assert {
    condition     = aws_sqs_queue_redrive_allow_policy.this.queue_url == aws_sqs_queue.this.url && aws_sqs_queue_policy.this.queue_url == aws_sqs_queue.this.url
    error_message = "The allow policy and the queue policy must target the DLQ URL."
  }

  assert {
    condition     = aws_sqs_queue_policy.this.policy == jsonencode(jsondecode(aws_sqs_queue_policy.this.policy)) && !strcontains(aws_sqs_queue_policy.this.policy, "\n")
    error_message = "The queue policy must be the minified JSON document."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms are off by default, so alarm_arns must be empty."
  }
}

# ---------------------------------------------------------------------------
# B2 caller_tags, B3 tag_precedence
# ---------------------------------------------------------------------------

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team       = "payments"
      CostCentre = "cc-42"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Team"] == "payments" && aws_sqs_queue.this.tags["CostCentre"] == "cc-42"
    error_message = "Caller tags must be kept on the queue."
  }

  assert {
    condition     = length(aws_sqs_queue.this.tags) == 6
    error_message = "The queue must carry the two caller tags plus the four governance tags."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "caller-name"
      ManagedBy   = "caller"
      Application = "caller-app"
      Environment = "caller-env"
      Team        = "payments"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Name"] == "shop-dev-orders-dlq" && aws_sqs_queue.this.tags["ManagedBy"] == "Terraform"
    error_message = "Governance Name and ManagedBy must win over caller tags."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Application"] == "shop" && aws_sqs_queue.this.tags["Environment"] == "dev"
    error_message = "Governance Application and Environment must win over caller tags."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Team"] == "payments"
    error_message = "A non-governance caller tag must be kept."
  }
}

run "tags_over_46_fail" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

# Keys starting with aws: are reserved by AWS in any casing.
run "tags_aws_prefix_fail" {
  command = plan

  variables {
    tags = { "AWS:Team" = "orders" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------
# B4 environment_label
# ---------------------------------------------------------------------------

run "environment_label_invalid" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_prod" {
  command = plan

  variables {
    environment       = "prod"
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-prod-orders"]
  }

  assert {
    condition     = aws_sqs_queue.this.name == "shop-prod-orders-dlq" && aws_sqs_queue.this.tags["Environment"] == "prod"
    error_message = "prod changes only the labels."
  }

  assert {
    condition = (
      aws_sqs_queue.this.message_retention_seconds == 1209600 &&
      aws_sqs_queue.this.max_message_size == 1048576 &&
      aws_sqs_queue.this.visibility_timeout_seconds == 30 &&
      aws_sqs_queue.this.receive_wait_time_seconds == 20 &&
      aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 300 &&
      aws_sqs_queue.this.fifo_queue == false
    )
    error_message = "prod must use the same defaults as dev."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "prod must not turn alarms on."
  }
}

# ---------------------------------------------------------------------------
# B5 long_name and name characters (V1)
# ---------------------------------------------------------------------------

run "long_name_standard_boundary" {
  command = plan

  variables {
    # "shop-dev-" is 9 characters; 9 + 67 = 76, the standard limit.
    name = join("", [for i in range(67) : "a"])
  }

  assert {
    condition     = length(aws_sqs_queue.this.name) == 80
    error_message = "A 76-character rendered name must give an 80-character DLQ name."
  }
}

run "long_name_standard_fails" {
  command = plan

  variables {
    name = join("", [for i in range(68) : "a"])
  }

  expect_failures = [var.name]
}

run "long_name_fifo_boundary" {
  command = plan

  variables {
    # 9 + 62 = 71, the FIFO limit; "-dlq.fifo" adds 9.
    name              = join("", [for i in range(62) : "a"])
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
  }

  assert {
    condition     = length(aws_sqs_queue.this.name) == 80
    error_message = "A 71-character rendered FIFO name must give an 80-character DLQ name."
  }
}

run "long_name_fifo_fails" {
  command = plan

  variables {
    name              = join("", [for i in range(63) : "a"])
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
  }

  expect_failures = [var.name]
}

run "name_characters_fail" {
  command = plan

  variables {
    name = "orders.v2"
  }

  expect_failures = [var.name]
}

run "application_characters_fail" {
  command = plan

  variables {
    application = "shop app"
  }

  expect_failures = [var.application]
}

# ---------------------------------------------------------------------------
# B6 kms_key
#
# kms_key_arn = null is rejected by nullable = false before any validation
# runs. Terraform reports that as a hard error, not a checkable failure, so
# expect_failures cannot catch it and there is no run for it here.
# ---------------------------------------------------------------------------

run "kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev-orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/aws/sqs"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_accepted" {
  command = plan

  variables {
    kms_key_arn = "0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
    error_message = "A key ID is accepted and the queue uses the ARN read back from the key."
  }
}

run "kms_wiring" {
  command = plan

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == var.kms_key_arn
    error_message = "The queue must be encrypted with the caller's key."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "The kms_key_arn output must equal the caller's key."
  }
}

run "kms_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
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

run "kms_wrong_spec_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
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

run "kms_wrong_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account_fails" {
  command = plan

  # The key reports an owner that is not the caller's account. 000000000000 is the
  # AWS documentation placeholder for a second account.
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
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

# ---------------------------------------------------------------------------
# B7 integration_contracts (V11) and wildcard check
# ---------------------------------------------------------------------------

run "producers_wrong_type_fails" {
  command = plan

  variables {
    producers = {
      queue = "arn:aws:sqs:us-east-1:111122223333:shop-dev-other"
    }
  }

  expect_failures = [var.producers]
}

run "producers_bad_key_fails" {
  command = plan

  variables {
    producers = {
      "orders-topic" = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    }
  }

  expect_failures = [var.producers]
}

run "source_queue_arns_wrong_type_fails" {
  command = plan

  variables {
    source_queue_arns = ["arn:aws:sns:us-east-1:111122223333:shop-dev-orders"]
  }

  expect_failures = [var.source_queue_arns]
}

run "integration_contracts_no_wildcards" {
  command   = apply
  state_key = "contracts"

  variables {
    producers = {
      Topic  = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      Rule   = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders"
      Bucket = "arn:aws:s3:::shop-dev-uploads"
      Worker = "arn:aws:iam::111122223333:role/shop-dev-worker"
    }
    queue_policy_statements = {
      OpsRead = {
        actions = ["sqs:GetQueueAttributes"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : alltrue(concat(
        [for a in flatten([s.Action]) : !strcontains(a, "*")],
        [s.Principal != "*"],
        [for i in flatten([for p in values(s.Principal) : p]) : i != "*"]
      )) if s.Sid != "DenyInsecureTransport"
    ])
    error_message = "Only the TLS deny may use a * principal or action."
  }

  assert {
    condition     = alltrue([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s.Resource == aws_sqs_queue.this.arn])
    error_message = "Every statement must be scoped to the DLQ ARN."
  }
}

# ---------------------------------------------------------------------------
# B8 alarms
# ---------------------------------------------------------------------------

run "alarms_on" {
  command   = apply
  state_key = "alarms_on"

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["dlq_visible_messages", "dlq_oldest_message_age"])
    error_message = "create = true must yield exactly dlq_visible_messages and dlq_oldest_message_age."
  }
}

run "alarms_disabled_key" {
  command   = apply
  state_key = "alarms_disabled"

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["dlq_oldest_message_age"]
    }
  }

  assert {
    condition     = keys(output.alarm_arns) == ["dlq_visible_messages"]
    error_message = "disabled must skip dlq_oldest_message_age."
  }
}

run "alarms_unknown_threshold_key_fails" {
  command = plan

  variables {
    alarms = {
      create     = true
      thresholds = { queue_oldest_message_age = 60 }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["queue_oldest_message_age"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_non_positive_threshold_fails" {
  command = plan

  variables {
    alarms = {
      create     = true
      thresholds = { dlq_visible_messages = 0 }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_bad_topic_fails" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# fifo_names, fifo_match (V6, V7), fifo_producers (V3, V5)
# ---------------------------------------------------------------------------

run "fifo_names" {
  command = plan

  variables {
    queue = {
      fifo                        = true
      content_based_deduplication = true
    }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.name == "shop-dev-orders-dlq.fifo"
    error_message = "A FIFO DLQ is named <rendered>-dlq.fifo."
  }

  assert {
    condition     = aws_sqs_queue.this.fifo_queue == true && aws_sqs_queue.this.content_based_deduplication == true
    error_message = "A FIFO DLQ sets fifo_queue and may set content-based deduplication."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Name"] == "shop-dev-orders-dlq"
    error_message = "The Name tag has no .fifo suffix."
  }

  assert {
    condition = alltrue([
      for alarm in values(local.alarms) : alarm.dimensions["QueueName"] == aws_sqs_queue.this.name
    ])
    error_message = "The alarm dimension QueueName must equal the queue name, including .fifo."
  }
}

run "fifo_match_fifo_source_on_standard_fails" {
  command = plan

  variables {
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
  }

  expect_failures = [var.source_queue_arns]
}

run "fifo_match_standard_source_on_fifo_fails" {
  command = plan

  variables {
    queue = { fifo = true }
  }

  expect_failures = [var.source_queue_arns]
}

run "fifo_match_sns_fifo_topic_on_standard_fails" {
  command = plan

  variables {
    producers = {
      Topic = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders.fifo"
    }
  }

  expect_failures = [var.producers]
}

run "fifo_match_sns_standard_topic_on_fifo_fails" {
  command = plan

  variables {
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
    producers = {
      Topic = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    }
  }

  expect_failures = [var.producers]
}

run "fifo_producers_s3_fails" {
  command = plan

  variables {
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
    producers = {
      Bucket = "arn:aws:s3:::shop-dev-uploads"
    }
  }

  expect_failures = [var.producers]
}

run "fifo_producers_eventbridge_fails" {
  command = plan

  variables {
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders.fifo"]
    producers = {
      Rule = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders"
    }
  }

  expect_failures = [var.producers]
}

# ---------------------------------------------------------------------------
# source_queue_arns (V9) and the same account and Region precondition
# ---------------------------------------------------------------------------

run "source_queue_arns_empty_fails" {
  command = plan

  variables {
    source_queue_arns = []
  }

  expect_failures = [var.source_queue_arns]
}

run "source_queue_arns_eleven_fails" {
  command = plan

  variables {
    source_queue_arns = [for i in range(11) : "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-${i}"]
  }

  expect_failures = [var.source_queue_arns]
}

run "source_queue_arns_duplicate_fails" {
  command = plan

  variables {
    source_queue_arns = [
      "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders",
      "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders",
    ]
  }

  expect_failures = [var.source_queue_arns]
}

run "source_queue_arns_ten_sorted" {
  command = plan

  variables {
    source_queue_arns = [for i in [9, 3, 7, 1, 5, 0, 8, 2, 6, 4] : "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-${i}"]
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).sourceQueueArns == [for i in range(10) : "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-${i}"]
    error_message = "Ten distinct sources pass, and the allow policy lists them sorted."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).redrivePermission == "byQueue"
    error_message = "The allow policy must be byQueue."
  }
}

run "source_queue_other_region_fails" {
  command   = apply
  state_key = "other_region"

  variables {
    source_queue_arns = ["arn:aws:sqs:eu-west-1:111122223333:shop-dev-orders"]
  }

  expect_failures = [aws_sqs_queue_redrive_allow_policy.this]
}

# Same Region, another account: 000000000000 is the AWS documentation placeholder for a second
# account. The precondition compares the account field as well as the Region.
run "source_queue_other_account_fails" {
  command   = apply
  state_key = "other_account"

  variables {
    source_queue_arns = ["arn:aws:sqs:us-east-1:000000000000:shop-dev-orders"]
  }

  expect_failures = [aws_sqs_queue_redrive_allow_policy.this]
}

run "source_queue_one_bad_of_two_fails" {
  command   = apply
  state_key = "one_bad_of_two"

  variables {
    source_queue_arns = [
      "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders",
      "arn:aws:sqs:us-east-1:000000000000:shop-dev-orders-priority",
    ]
  }

  expect_failures = [aws_sqs_queue_redrive_allow_policy.this]
}

run "source_queue_name_over_80_with_fifo_fails" {
  command = plan

  variables {
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(76) : "s"])}.fifo"]
  }

  expect_failures = [var.source_queue_arns]
}

run "source_queue_name_80_with_fifo_passes" {
  command = plan

  variables {
    queue             = { fifo = true }
    source_queue_arns = ["arn:aws:sqs:us-east-1:111122223333:${join("", [for i in range(75) : "s"])}.fifo"]
  }

  assert {
    condition     = length(split(":", var.source_queue_arns[0])[5]) == 80
    error_message = "A 75-character name plus .fifo (80 characters) must pass."
  }
}

# ---------------------------------------------------------------------------
# producer_policy (V3, V4, V8)
# ---------------------------------------------------------------------------

run "producer_policy" {
  command   = apply
  state_key = "producers"

  variables {
    producers = {
      Topic  = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      Rule   = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders"
      Bucket = "arn:aws:s3:::shop-dev-uploads"
      Worker = "arn:aws:iam::111122223333:role/shop-dev-worker"
    }
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Version == "2012-10-17"
    error_message = "The queue policy must set Version 2012-10-17."
  }

  assert {
    condition     = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s.Sid] == ["DenyInsecureTransport", "ProducerBucket", "ProducerRule", "ProducerTopic", "ProducerWorker"]
    error_message = "One Producer<Key> statement per producer plus the TLS deny."
  }

  assert {
    condition     = alltrue([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s.Action == "sqs:SendMessage" && s.Effect == "Allow" if startswith(s.Sid, "Producer")])
    error_message = "Producer statements must allow only sqs:SendMessage."
  }

  assert {
    condition = (
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerTopic"]).Principal == { Service = "sns.amazonaws.com" } &&
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerTopic"]).Condition == {
        ArnEquals    = { "aws:SourceArn" = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    )
    error_message = "The SNS producer statement must use sns.amazonaws.com with ArnEquals SourceArn and SourceAccount."
  }

  assert {
    condition = (
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerRule"]).Principal == { Service = "events.amazonaws.com" } &&
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerRule"]).Condition == {
        ArnEquals    = { "aws:SourceArn" = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    )
    error_message = "The EventBridge producer statement must use events.amazonaws.com with ArnEquals SourceArn and SourceAccount."
  }

  assert {
    condition = (
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerBucket"]).Principal == { Service = "s3.amazonaws.com" } &&
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerBucket"]).Condition == {
        ArnLike      = { "aws:SourceArn" = "arn:aws:s3:::shop-dev-uploads" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    )
    error_message = "The S3 producer statement must use s3.amazonaws.com with ArnLike SourceArn and the caller's SourceAccount."
  }

  assert {
    condition = (
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerWorker"]).Principal == { AWS = "arn:aws:iam::111122223333:role/shop-dev-worker" } &&
      !contains(keys(one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "ProducerWorker"])), "Condition")
    )
    error_message = "The role producer statement must name the role as an AWS principal with no conditions."
  }
}

run "producer_policy_budget_fails" {
  command = plan

  variables {
    producers = { for i in range(20) : "Role${i}" => "arn:aws:iam::111122223333:role/shop-dev-role-${i}" }
  }

  expect_failures = [var.producers]
}

run "producer_policy_budget_with_statements_fails" {
  command = plan

  variables {
    producers = { for i in range(18) : "Role${i}" => "arn:aws:iam::111122223333:role/shop-dev-role-${i}" }
    queue_policy_statements = {
      OpsRead = {
        actions = ["sqs:GetQueueAttributes"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
      OpsPeek = {
        actions = ["sqs:ReceiveMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.producers]
}

run "producer_policy_budget_boundary" {
  command = plan

  variables {
    producers = { for i in range(19) : "Role${i}" => "arn:aws:iam::111122223333:role/shop-dev-role-${i}" }
  }

  assert {
    condition     = length(local.queue_policy_document.Statement) == 20
    error_message = "1 TLS deny plus 19 producers is exactly the 20-statement budget."
  }
}

# Principals and conditions are counted per queue policy, across all statements (AWS General
# Reference, SQS quotas). The TLS deny counts one principal and one condition.
run "policy_principals_total_fails" {
  command = plan

  variables {
    producers = { for i in range(10) : "Role${i}" => "arn:aws:iam::111122223333:role/shop-dev-role-${i}" }
    queue_policy_statements = {
      OpsRead = {
        actions    = ["sqs:ReceiveMessage"]
        principals = [{ type = "AWS", identifiers = [for i in range(40) : "arn:aws:iam::111122223333:role/shop-dev-ops-${i}"] }]
      }
    }
  }

  # 1 + 10 + 40 = 51 principals, each statement within its own limit.
  expect_failures = [var.producers]
}

run "policy_principals_total_boundary" {
  command = plan

  variables {
    producers = { for i in range(10) : "Role${i}" => "arn:aws:iam::111122223333:role/shop-dev-role-${i}" }
    queue_policy_statements = {
      OpsRead = {
        actions    = ["sqs:ReceiveMessage"]
        principals = [{ type = "AWS", identifiers = [for i in range(39) : "arn:aws:iam::111122223333:role/shop-dev-ops-${i}"] }]
      }
    }
  }

  assert {
    condition     = sum([for s in local.queue_policy_document.Statement : s.Principal == "*" ? 1 : length(flatten([for p in values(s.Principal) : p]))]) == 50
    error_message = "1 + 10 + 39 = 50 principals must pass, and the policy document must name exactly 50."
  }
}

run "policy_conditions_total_fails" {
  command = plan

  variables {
    producers = { for i in range(5) : "Topic${i}" => "arn:aws:sns:us-east-1:111122223333:shop-dev-topic-${i}" }
  }

  # 1 + 5 * 2 = 11 conditions.
  expect_failures = [var.producers]
}

run "policy_conditions_total_with_statements_fails" {
  command = plan

  variables {
    producers = {
      Rule = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders"
    }
    queue_policy_statements = {
      BusDlq = {
        actions    = ["sqs:SendMessage"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [
          for i in range(8) : {
            test     = "StringEquals"
            variable = "aws:PrincipalTag/k${i}"
            values   = ["v"]
          }
        ]
      }
    }
  }

  # 1 + 2 + 8 = 11 conditions; the statement alone is within its own limit.
  expect_failures = [var.producers]
}

run "policy_conditions_total_boundary" {
  command = plan

  variables {
    producers = {
      Topic  = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      Rule   = "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders"
      Bucket = "arn:aws:s3:::shop-dev-uploads"
      Audit  = "arn:aws:sns:us-east-1:111122223333:shop-dev-audit"
      Worker = "arn:aws:iam::111122223333:role/shop-dev-worker"
    }
    queue_policy_statements = {
      BusDlq = {
        actions    = ["sqs:SendMessage"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [
          {
            test     = "ArnEquals"
            variable = "aws:SourceArn"
            values   = ["arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders"]
          },
        ]
      }
    }
  }

  assert {
    condition     = sum([for s in local.queue_policy_document.Statement : length(flatten([for test in values(try(s.Condition, {})) : keys(test)]))]) == 10
    error_message = "1 + 4 * 2 + 0 + 1 = 10 conditions must pass, and the policy document must hold exactly 10."
  }
}

run "producer_s3_small_message_size_fails" {
  command = plan

  variables {
    queue = { max_message_size = 65535 }
    producers = {
      Bucket = "arn:aws:s3:::shop-dev-uploads"
    }
  }

  expect_failures = [var.producers]
}

run "producer_s3_minimum_message_size_passes" {
  command = plan

  variables {
    queue = { max_message_size = 65536 }
    producers = {
      Bucket = "arn:aws:s3:::shop-dev-uploads"
    }
  }

  assert {
    condition     = aws_sqs_queue.this.max_message_size == 65536
    error_message = "An s3 producer passes at 65536 bytes."
  }
}

# ---------------------------------------------------------------------------
# queue_policy_statements
# ---------------------------------------------------------------------------

run "queue_policy_statements_applied" {
  command   = apply
  state_key = "statements"

  variables {
    queue_policy_statements = {
      BusDlq = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "Service"
            identifiers = ["events.amazonaws.com"]
          }
        ]
        conditions = [
          {
            test     = "ArnEquals"
            variable = "aws:SourceArn"
            values   = ["arn:aws:events:us-east-1:111122223333:event-bus/shop-dev"]
          }
        ]
      }
    }
  }

  assert {
    condition     = [for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s.Sid] == ["DenyInsecureTransport", "BusDlq"]
    error_message = "A caller statement is added and the TLS deny stays."
  }

  assert {
    condition = (
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "BusDlq"]).Effect == "Allow" &&
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "BusDlq"]).Action == ["sqs:SendMessage"] &&
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "BusDlq"]).Principal == { Service = ["events.amazonaws.com"] } &&
      one([for s in jsondecode(aws_sqs_queue_policy.this.policy).Statement : s if s.Sid == "BusDlq"]).Condition == {
        ArnEquals = { "aws:SourceArn" = ["arn:aws:events:us-east-1:111122223333:event-bus/shop-dev"] }
      }
    )
    error_message = "The caller statement must keep its effect, actions and conditions."
  }
}

# The key becomes the statement Sid, so it must be ASCII letters and digits starting with a letter.
run "queue_policy_statements_bad_key_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      "allow-ops" = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_reserved_tls_key_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      DenyInsecureTransport = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_reserved_producer_key_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      ProducerExtra = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_star_principal_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Open = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["*"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_star_action_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions = ["*"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_sqs_star_action_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions = ["sqs:*"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_too_many_actions_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions = [
          "sqs:SendMessage",
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes",
          "sqs:GetQueueUrl",
          "sqs:ChangeMessageVisibility",
          "sqs:ListDeadLetterSourceQueues",
          "sqs:StartMessageMoveTask",
        ]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_too_many_conditions_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
        conditions = [
          for i in range(11) : {
            test     = "StringEquals"
            variable = "aws:PrincipalTag/k${i}"
            values   = ["v"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_too_many_principals_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = [for i in range(51) : "arn:aws:iam::111122223333:role/shop-dev-ops-${i}"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_bad_effect_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        effect  = "allow"
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "AWS"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_no_actions_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions    = []
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_no_identifiers_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions    = ["sqs:SendMessage"]
        principals = [{ type = "AWS", identifiers = [] }]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_no_principals_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions    = ["sqs:SendMessage"]
        principals = []
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

run "queue_policy_statements_minimum_passes" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions    = ["sqs:SendMessage"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"] }]
      }
    }
  }

  assert {
    condition     = contains([for s in local.queue_policy_document.Statement : s.Sid], "Ops")
    error_message = "One action and one principal identifier is the minimum statement and must pass."
  }
}

# The policy-size precondition measures the minified JSON that AWS receives. The policy is the TLS
# deny plus one statement whose single principal identifier is padded: 431 bytes of fixed JSON plus
# the padding, so 7762 characters of padding render 8193 bytes and 7761 render exactly 8192.
run "policy_size_limit_fails" {
  command   = apply
  state_key = "policy_size"

  variables {
    queue_policy_statements = {
      Big = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/${replace(format("%7762s", ""), " ", "p")}"] }]
      }
    }
  }

  expect_failures = [aws_sqs_queue_policy.this]
}

run "policy_size_limit_boundary_passes" {
  command   = apply
  state_key = "policy_size_boundary"

  variables {
    queue_policy_statements = {
      Big = {
        actions    = ["sqs:GetQueueAttributes"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/${replace(format("%7761s", ""), " ", "p")}"] }]
      }
    }
  }

  assert {
    condition     = length(aws_sqs_queue_policy.this.policy) == 8192 && !strcontains(aws_sqs_queue_policy.this.policy, " ")
    error_message = "A minified policy of exactly 8192 bytes must pass."
  }
}

run "queue_policy_statements_bad_principal_type_fails" {
  command = plan

  variables {
    queue_policy_statements = {
      Ops = {
        actions = ["sqs:SendMessage"]
        principals = [
          {
            type        = "User"
            identifiers = ["arn:aws:iam::111122223333:role/shop-dev-ops"]
          }
        ]
      }
    }
  }

  expect_failures = [var.queue_policy_statements]
}

# ---------------------------------------------------------------------------
# ranges (V2, V13)
# ---------------------------------------------------------------------------

run "ranges_retention_low_fails" {
  command = plan

  variables {
    queue = { message_retention_seconds = 59 }
  }

  expect_failures = [var.queue]
}

run "ranges_retention_high_fails" {
  command = plan

  variables {
    queue = { message_retention_seconds = 1209601 }
  }

  expect_failures = [var.queue]
}

run "ranges_retention_fraction_fails" {
  command = plan

  variables {
    queue = { message_retention_seconds = 60.5 }
  }

  expect_failures = [var.queue]
}

run "ranges_visibility_fails" {
  command = plan

  variables {
    queue = { visibility_timeout_seconds = 43201 }
  }

  expect_failures = [var.queue]
}

run "ranges_message_size_low_fails" {
  command = plan

  variables {
    queue = { max_message_size = 1023 }
  }

  expect_failures = [var.queue]
}

run "ranges_message_size_high_fails" {
  command = plan

  variables {
    queue = { max_message_size = 1048577 }
  }

  expect_failures = [var.queue]
}

run "ranges_wait_time_fails" {
  command = plan

  variables {
    queue = { receive_wait_time_seconds = 21 }
  }

  expect_failures = [var.queue]
}

run "ranges_reuse_period_low_fails" {
  command = plan

  variables {
    queue = { kms_data_key_reuse_period_seconds = 59 }
  }

  expect_failures = [var.queue]
}

run "ranges_reuse_period_high_fails" {
  command = plan

  variables {
    queue = { kms_data_key_reuse_period_seconds = 86401 }
  }

  expect_failures = [var.queue]
}

run "ranges_content_dedup_on_standard_fails" {
  command = plan

  variables {
    queue = { content_based_deduplication = true }
  }

  expect_failures = [var.queue]
}

run "ranges_overrides_applied" {
  command = plan

  variables {
    queue = {
      message_retention_seconds         = 60
      visibility_timeout_seconds        = 43200
      max_message_size                  = 1024
      receive_wait_time_seconds         = 0
      kms_data_key_reuse_period_seconds = 86400
    }
  }

  assert {
    condition = (
      aws_sqs_queue.this.message_retention_seconds == 60 &&
      aws_sqs_queue.this.visibility_timeout_seconds == 43200 &&
      aws_sqs_queue.this.max_message_size == 1024 &&
      aws_sqs_queue.this.receive_wait_time_seconds == 0 &&
      aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 86400
    )
    error_message = "Boundary values of every queue field are accepted and applied."
  }
}

# ---------------------------------------------------------------------------
# alarm_thresholds
# ---------------------------------------------------------------------------

run "alarm_thresholds_default" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = local.alarms["dlq_oldest_message_age"].threshold == 604800 && local.alarms["dlq_visible_messages"].threshold == 1
    error_message = "Default thresholds are 1 message and floor(1209600 / 2) seconds."
  }

  assert {
    condition = alltrue([
      for alarm in values(local.alarms) : (
        alarm.namespace == "AWS/SQS" &&
        alarm.statistic == "Maximum" &&
        alarm.period == 300 &&
        alarm.evaluation_periods == 1 &&
        alarm.comparison_operator == "GreaterThanOrEqualToThreshold" &&
        alarm.treat_missing_data == "notBreaching"
      )
    ])
    error_message = "Both alarms use AWS/SQS, Maximum, period 300, one period, >= and notBreaching."
  }

  assert {
    condition     = local.alarms["dlq_visible_messages"].metric_name == "ApproximateNumberOfMessagesVisible" && local.alarms["dlq_oldest_message_age"].metric_name == "ApproximateAgeOfOldestMessage"
    error_message = "The alarms watch ApproximateNumberOfMessagesVisible and ApproximateAgeOfOldestMessage."
  }
}

run "alarm_thresholds_follow_retention" {
  command = plan

  variables {
    queue = { message_retention_seconds = 86401 }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
    }
  }

  assert {
    condition     = local.alarms["dlq_oldest_message_age"].threshold == 43200
    error_message = "The age threshold is floor(retention / 2)."
  }
}

run "alarm_thresholds_override" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      thresholds = {
        dlq_oldest_message_age = 3600
        dlq_visible_messages   = 5
      }
    }
  }

  assert {
    condition     = local.alarms["dlq_oldest_message_age"].threshold == 3600 && local.alarms["dlq_visible_messages"].threshold == 5
    error_message = "A thresholds override wins over the default."
  }
}

# ---------------------------------------------------------------------------
# outputs
# ---------------------------------------------------------------------------

run "outputs" {
  command   = apply
  state_key = "outputs"

  assert {
    condition     = output.kms_key_arn != null && output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"
    error_message = "kms_key_arn is never null and equals the key."
  }

  assert {
    condition = (
      output.id == aws_sqs_queue.this.id &&
      output.arn == aws_sqs_queue.this.arn &&
      output.name == aws_sqs_queue.this.name &&
      output.url == aws_sqs_queue.this.url
    )
    error_message = "id, arn, name and url come from the queue resource."
  }
}

run "outputs_surface" {
  command = plan

  assert {
    condition     = toset(keys(run.outputs)) == toset(["id", "arn", "name", "url", "kms_key_arn", "alarm_arns"])
    error_message = "The module exports only id, arn, name, url, kms_key_arn and alarm_arns."
  }
}

# ---------------------------------------------------------------------------
# alarm_warning
# ---------------------------------------------------------------------------

run "alarm_warning" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarm_topic]
}
