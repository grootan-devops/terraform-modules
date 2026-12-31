variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_sqs_queue" {
    defaults = {
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders"
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"
    }
  }

  override_resource {
    target = aws_sqs_queue.dlq
    values = {
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-orders-dlq"
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_sqs_queue.this.name == "shop-dev-orders" && !aws_sqs_queue.this.fifo_queue && !aws_sqs_queue.this.content_based_deduplication && aws_sqs_queue.this.visibility_timeout_seconds == 30 && aws_sqs_queue.this.message_retention_seconds == 345600 && aws_sqs_queue.this.delay_seconds == 0 && aws_sqs_queue.this.max_message_size == 1048576 && aws_sqs_queue.this.receive_wait_time_seconds == 20
    error_message = "The queue must be a standard queue with long polling, 4 days and 1 MiB."
  }

  assert {
    condition     = aws_sqs_queue.this.kms_master_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 300 && aws_sqs_queue.dlq[0].kms_master_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_sqs_queue.dlq[0].kms_data_key_reuse_period_seconds == 300
    error_message = "Both queues must use your key."
  }

  assert {
    condition     = aws_sqs_queue.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" }) && aws_sqs_queue.dlq[0].tags["Name"] == "shop-dev-orders-dlq"
    error_message = "The queues must have the governance tags."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].name == "shop-dev-orders-dlq" && aws_sqs_queue.dlq[0].message_retention_seconds == 1209600 && aws_sqs_queue.dlq[0].delay_seconds == 0 && aws_sqs_queue.dlq[0].max_message_size == 1048576 && aws_sqs_queue.dlq[0].receive_wait_time_seconds == 20 && aws_sqs_queue.dlq[0].visibility_timeout_seconds == 30 && !aws_sqs_queue.dlq[0].fifo_queue
    error_message = "The dead-letter queue must keep messages for 14 days."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this[0].redrive_policy) == { deadLetterTargetArn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq", maxReceiveCount = 5 } && aws_sqs_queue_redrive_policy.this[0].queue_url == aws_sqs_queue.this.url
    error_message = "Messages must move after 5 receives."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.dlq[0].redrive_allow_policy) == { redrivePermission = "byQueue", sourceQueueArns = ["arn:aws:sqs:us-east-1:111122223333:shop-dev-orders"] } && aws_sqs_queue_redrive_allow_policy.dlq[0].queue_url == aws_sqs_queue.dlq[0].url
    error_message = "Only this queue may use its dead-letter queue."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy) == { redrivePermission = "denyAll" } && aws_sqs_queue_redrive_allow_policy.this.queue_url == aws_sqs_queue.this.url
    error_message = "No queue may use this queue as its dead-letter queue."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy) == { Version = "2012-10-17", Statement = [{ Action = "sqs:*", Condition = { Bool = { "aws:SecureTransport" = "false" } }, Effect = "Deny", Principal = { AWS = "*" }, Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Sid = "DenyWithoutTls" }] } && aws_sqs_queue_policy.this.queue_url == aws_sqs_queue.this.url
    error_message = "The policy must only refuse calls without TLS, so no other account has access."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.dlq[0].policy) == { Version = "2012-10-17", Statement = [{ Action = "sqs:*", Condition = { Bool = { "aws:SecureTransport" = "false" } }, Effect = "Deny", Principal = { AWS = "*" }, Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq", Sid = "DenyWithoutTls" }] } && aws_sqs_queue_policy.dlq[0].queue_url == aws_sqs_queue.dlq[0].url
    error_message = "The dead-letter queue must refuse calls without TLS too."
  }

  assert {
    condition     = output.id == aws_sqs_queue.this.url && output.url == aws_sqs_queue.this.url && output.arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" && output.ready_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" && output.dead_letter_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders-dlq" && output.dead_letter_url == aws_sqs_queue.dlq[0].url && length(output.alarm_arns) == 0
    error_message = "The outputs must name both queues, and there is no alarm."
  }

  assert {
    condition     = jsondecode(output.consumer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReceiveMessages", Effect = "Allow", Action = ["sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ReceiveMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }, { Sid = "KeyToReceive", Effect = "Allow", Action = ["kms:Decrypt"], Resource = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }] }
    error_message = "The consumer receives from this queue only."
  }

  assert {
    condition     = jsondecode(output.producer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "SendMessages", Effect = "Allow", Action = ["sqs:GetQueueUrl", "sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }, { Sid = "KeyToSend", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }] }
    error_message = "The producer sends to this queue only."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                              = null
    encryption                        = null
    fifo                              = null
    content_based_deduplication       = null
    deduplication_scope               = null
    fifo_throughput_limit             = null
    visibility_timeout_seconds        = null
    message_retention_seconds         = null
    delay_seconds                     = null
    max_message_size                  = null
    receive_wait_time_seconds         = null
    kms_data_key_reuse_period_seconds = null
    dead_letter_queue                 = null
    redrive_sources                   = null
    producers                         = null
    consumers                         = null
    policy_statements                 = null
    alarms                            = null
  }

  assert {
    condition     = aws_sqs_queue.this.receive_wait_time_seconds == 20 && aws_sqs_queue.this.message_retention_seconds == 345600 && aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 300 && aws_sqs_queue.dlq[0].message_retention_seconds == 1209600 && length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 1 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    dead_letter_queue = { create = null, existing = null, max_receive_count = null, message_retention_seconds = null }
    alarms            = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    policy_statements = { Send = { effect = null, actions = ["sqs:SendMessage"], service_principals = null, aws_principals = ["arn:aws:iam::111122223333:root"], conditions = null } }
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].message_retention_seconds == 1209600 && jsondecode(aws_sqs_queue_redrive_policy.this[0].redrive_policy).maxReceiveCount == 5 && length(output.alarm_arns) == 0 && jsondecode(aws_sqs_queue_policy.this.policy).Statement[1] == { Sid = "Send", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { AWS = ["arn:aws:iam::111122223333:root"] } }
    error_message = "null in a field must be the same as not set."
  }
}

run "highest" {
  command = apply

  variables {
    visibility_timeout_seconds        = 43200
    message_retention_seconds         = 1209600
    delay_seconds                     = 900
    max_message_size                  = 1048576
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 86400
    tags                              = { Team = "data", Environment = "wrong" }
    dead_letter_queue                 = { max_receive_count = 1000, message_retention_seconds = 1209600 }
  }

  assert {
    condition     = aws_sqs_queue.this.visibility_timeout_seconds == 43200 && aws_sqs_queue.this.message_retention_seconds == 1209600 && aws_sqs_queue.this.delay_seconds == 900 && aws_sqs_queue.this.max_message_size == 1048576 && aws_sqs_queue.this.receive_wait_time_seconds == 20 && aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 86400
    error_message = "Each value must reach the queue."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].visibility_timeout_seconds == 43200 && aws_sqs_queue.dlq[0].message_retention_seconds == 1209600 && aws_sqs_queue.dlq[0].delay_seconds == 0 && aws_sqs_queue.dlq[0].max_message_size == 1048576 && aws_sqs_queue.dlq[0].receive_wait_time_seconds == 20 && aws_sqs_queue.dlq[0].kms_data_key_reuse_period_seconds == 86400 && jsondecode(aws_sqs_queue_redrive_policy.this[0].redrive_policy).maxReceiveCount == 1000
    error_message = "Each value must reach the dead-letter queue."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Team"] == "data" && aws_sqs_queue.this.tags["Environment"] == "dev" && aws_sqs_queue.dlq[0].tags["Team"] == "data"
    error_message = "Your tags must reach both queues, and the governance tags win."
  }
}

run "lowest" {
  command = apply

  variables {
    visibility_timeout_seconds        = 0
    message_retention_seconds         = 60
    delay_seconds                     = 0
    max_message_size                  = 1024
    receive_wait_time_seconds         = 0
    kms_data_key_reuse_period_seconds = 60
    tags                              = { Team = "data", Environment = "wrong" }
    dead_letter_queue                 = { max_receive_count = 1, message_retention_seconds = 60 }
  }

  assert {
    condition     = aws_sqs_queue.this.visibility_timeout_seconds == 0 && aws_sqs_queue.this.message_retention_seconds == 60 && aws_sqs_queue.this.delay_seconds == 0 && aws_sqs_queue.this.max_message_size == 1024 && aws_sqs_queue.this.receive_wait_time_seconds == 0 && aws_sqs_queue.this.kms_data_key_reuse_period_seconds == 60
    error_message = "Each value must reach the queue."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].visibility_timeout_seconds == 0 && aws_sqs_queue.dlq[0].message_retention_seconds == 60 && aws_sqs_queue.dlq[0].delay_seconds == 0 && aws_sqs_queue.dlq[0].max_message_size == 1024 && aws_sqs_queue.dlq[0].receive_wait_time_seconds == 0 && aws_sqs_queue.dlq[0].kms_data_key_reuse_period_seconds == 60 && jsondecode(aws_sqs_queue_redrive_policy.this[0].redrive_policy).maxReceiveCount == 1
    error_message = "Each value must reach the dead-letter queue."
  }

  assert {
    condition     = aws_sqs_queue.this.tags["Team"] == "data" && aws_sqs_queue.this.tags["Environment"] == "dev" && aws_sqs_queue.dlq[0].tags["Team"] == "data"
    error_message = "Your tags must reach both queues, and the governance tags win."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_sqs_queue.this.sqs_managed_sse_enabled && aws_sqs_queue.this.kms_master_key_id == null && aws_sqs_queue.dlq[0].sqs_managed_sse_enabled && aws_sqs_queue.dlq[0].kms_master_key_id == null && length(data.aws_kms_key.this) == 0
    error_message = "Both queues must use the key of SQS."
  }

  assert {
    condition     = length(jsondecode(output.consumer_policy_json).Statement) == 1 && length(jsondecode(output.producer_policy_json).Statement) == 1
    error_message = "Without a key of yours there is no key statement."
  }
}

run "fifo" {
  command = apply

  variables {
    fifo = true
  }

  assert {
    condition     = aws_sqs_queue.this.name == "shop-dev-orders.fifo" && aws_sqs_queue.this.fifo_queue && aws_sqs_queue.this.deduplication_scope == "queue" && aws_sqs_queue.this.fifo_throughput_limit == "perQueue" && !aws_sqs_queue.this.content_based_deduplication && aws_sqs_queue.this.tags["Name"] == "shop-dev-orders"
    error_message = "A FIFO queue must have the suffix and the normal throughput."
  }

  assert {
    condition     = aws_sqs_queue.dlq[0].name == "shop-dev-orders-dlq.fifo" && aws_sqs_queue.dlq[0].fifo_queue && aws_sqs_queue.dlq[0].deduplication_scope == "queue" && aws_sqs_queue.dlq[0].fifo_throughput_limit == "perQueue"
    error_message = "The dead-letter queue must be a FIFO queue too."
  }
}

run "fifo_high_throughput" {
  command = apply

  variables {
    fifo                        = true
    content_based_deduplication = true
    deduplication_scope         = "messageGroup"
    fifo_throughput_limit       = "perMessageGroupId"
    alarms                      = { create = true, thresholds = { backlog = 5 } }
  }

  assert {
    condition     = aws_sqs_queue.this.content_based_deduplication && aws_sqs_queue.this.deduplication_scope == "messageGroup" && aws_sqs_queue.this.fifo_throughput_limit == "perMessageGroupId" && aws_sqs_queue.dlq[0].content_based_deduplication && aws_sqs_queue.dlq[0].deduplication_scope == "messageGroup" && aws_sqs_queue.dlq[0].fifo_throughput_limit == "perMessageGroupId"
    error_message = "High throughput must reach both queues."
  }

  assert {
    condition     = local.alarms["backlog"].dimensions.QueueName == "shop-dev-orders.fifo" && local.alarms["dead_letter_messages"].dimensions.QueueName == "shop-dev-orders-dlq.fifo"
    error_message = "The alarms must use the full names."
  }
}

run "fifo_group_scope" {
  command = apply

  variables {
    fifo                  = true
    deduplication_scope   = "messageGroup"
    fifo_throughput_limit = "perQueue"
  }

  assert {
    condition     = aws_sqs_queue.this.deduplication_scope == "messageGroup" && aws_sqs_queue.this.fifo_throughput_limit == "perQueue"
    error_message = "The scope works without high throughput."
  }
}

run "dead_letter_on" {
  command   = apply
  state_key = "dlq"

  assert {
    condition     = length(aws_sqs_queue.dlq) == 1
    error_message = "The dead-letter queue is on by default."
  }
}

run "dead_letter_existing" {
  command   = apply
  state_key = "dlq"

  variables {
    dead_letter_queue = { existing = { arn = "arn:aws:sqs:us-east-1:111122223333:shared-failed" }, max_receive_count = 3 }
  }

  assert {
    condition     = length(aws_sqs_queue.dlq) == 0 && length(aws_sqs_queue_policy.dlq) == 0 && length(aws_sqs_queue_redrive_allow_policy.dlq) == 0 && output.dead_letter_arn == null && output.dead_letter_url == null
    error_message = "No dead-letter queue must be created."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_policy.this[0].redrive_policy) == { deadLetterTargetArn = "arn:aws:sqs:us-east-1:111122223333:shared-failed", maxReceiveCount = 3 }
    error_message = "Failed messages must go to your queue."
  }

  assert {
    condition     = output.arn == run.dead_letter_on.arn
    error_message = "The queue must stay."
  }
}

run "dead_letter_off" {
  command   = apply
  state_key = "dlq"

  variables {
    dead_letter_queue = { create = false }
    alarms            = { create = true }
  }

  assert {
    condition     = length(aws_sqs_queue.dlq) == 0 && length(aws_sqs_queue_policy.dlq) == 0 && length(aws_sqs_queue_redrive_allow_policy.dlq) == 0 && output.dead_letter_arn == null && output.dead_letter_url == null
    error_message = "No dead-letter queue must be created."
  }

  assert {
    condition     = length(aws_sqs_queue_redrive_policy.this) == 0 && toset(keys(local.alarms)) == toset(["oldest_message_age"]) && output.arn == run.dead_letter_on.arn
    error_message = "No redrive and no alarm for it, and the queue must stay."
  }
}

run "dead_letter_existing_fifo" {
  command = apply

  variables {
    fifo              = true
    dead_letter_queue = { existing = { arn = "arn:aws:sqs:us-east-1:111122223333:shared-failed.fifo" } }
  }

  assert {
    condition     = length(aws_sqs_queue.dlq) == 0 && length(aws_sqs_queue_policy.dlq) == 0 && length(aws_sqs_queue_redrive_allow_policy.dlq) == 0 && output.dead_letter_arn == null && output.dead_letter_url == null
    error_message = "No dead-letter queue must be created."
  }
}

run "shared_dead_letter_queue" {
  command   = apply
  state_key = "sources"

  variables {
    dead_letter_queue         = { create = false }
    message_retention_seconds = 1209600
    redrive_sources           = { b = "arn:aws:sqs:us-east-1:111122223333:b", a = "arn:aws:sqs:us-east-1:111122223333:a", again = "arn:aws:sqs:us-east-1:111122223333:a" }
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy) == { redrivePermission = "byQueue", sourceQueueArns = ["arn:aws:sqs:us-east-1:111122223333:a", "arn:aws:sqs:us-east-1:111122223333:b"] }
    error_message = "Exactly the given queues may use it."
  }
}

run "shared_dead_letter_queue_all" {
  command   = apply
  state_key = "sources"

  variables {
    redrive_sources = { all = "*" }
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy) == { redrivePermission = "allowAll" }
    error_message = "Every queue of the account may use it."
  }
}

run "shared_dead_letter_queue_off" {
  command   = apply
  state_key = "sources"

  assert {
    condition     = jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy) == { redrivePermission = "denyAll" }
    error_message = "No queue may use it any more."
  }
}

run "fifo_sources" {
  command = apply

  variables {
    fifo            = true
    redrive_sources = { q0 = "arn:aws:sqs:us-east-1:111122223333:q0.fifo", q1 = "arn:aws:sqs:us-east-1:111122223333:q1.fifo", q2 = "arn:aws:sqs:us-east-1:111122223333:q2.fifo", q3 = "arn:aws:sqs:us-east-1:111122223333:q3.fifo", q4 = "arn:aws:sqs:us-east-1:111122223333:q4.fifo", q5 = "arn:aws:sqs:us-east-1:111122223333:q5.fifo", q6 = "arn:aws:sqs:us-east-1:111122223333:q6.fifo", q7 = "arn:aws:sqs:us-east-1:111122223333:q7.fifo", q8 = "arn:aws:sqs:us-east-1:111122223333:q8.fifo", q9 = "arn:aws:sqs:us-east-1:111122223333:q9.fifo" }
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_redrive_allow_policy.this.redrive_allow_policy).sourceQueueArns) == 10
    error_message = "10 FIFO queues are allowed."
  }
}

run "access" {
  command   = apply
  state_key = "access"

  variables {
    producers = {
      topic      = "arn:aws:sns:us-east-1:444455556666:orders"
      topic-fifo = "arn:aws:sns:us-east-1:111122223333:orders.fifo"
      bucket     = "arn:aws:s3:::shop-files"
      rule       = "arn:aws:events:us-east-1:111122223333:rule/shop/new-*"
      bus        = "arn:aws:events:us-east-1:111122223333:event-bus/shop"
      role       = "arn:aws:iam::111122223333:role/app"
      partner    = "arn:aws:iam::444455556666:root"
    }
    consumers = { worker = "arn:aws:iam::111122223333:role/worker", again = "arn:aws:iam::111122223333:role/worker", partner = "arn:aws:iam::444455556666:user/ops/jane" }
    policy_statements = {
      Organization = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }] }
      Service      = { actions = ["sqs:SendMessage"], service_principals = ["sns.ap-east-1.amazonaws.com"], conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:sns:ap-east-1:111122223333:orders"] }, { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] }
      NoPurge      = { effect = "Deny", actions = ["sqs:Purge*"], aws_principals = ["arn:aws:iam::111122223333:role/app"] }
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement.Sid] == ["DenyWithoutTls", "ProducerEvents", "ProducerIam", "ProducerS3", "ProducerSns", "Consumers", "NoPurge", "Organization", "Service"]
    error_message = "One statement for TLS, for each kind of producer, for the consumers and for each own one."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[1] == { Sid = "ProducerEvents", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { Service = ["events.amazonaws.com"] }, Condition = { ArnLike = { "aws:SourceArn" = ["arn:aws:events:us-east-1:111122223333:event-bus/shop", "arn:aws:events:us-east-1:111122223333:rule/shop/new-*"] } } }
    error_message = "EventBridge must send only for these rules and buses."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[2] == { Sid = "ProducerIam", Effect = "Allow", Action = ["sqs:GetQueueUrl", "sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { AWS = ["arn:aws:iam::111122223333:role/app", "arn:aws:iam::444455556666:root"] } }
    error_message = "Exactly the given roles and accounts may send."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[3] == { Sid = "ProducerS3", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { Service = ["s3.amazonaws.com"] }, Condition = { ArnLike = { "aws:SourceArn" = ["arn:aws:s3:::shop-files"] }, StringEquals = { "aws:SourceAccount" = "111122223333" } } }
    error_message = "S3 must send only for this bucket of this account."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[4] == { Sid = "ProducerSns", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { Service = ["sns.amazonaws.com"] }, Condition = { ArnLike = { "aws:SourceArn" = ["arn:aws:sns:us-east-1:111122223333:orders.fifo", "arn:aws:sns:us-east-1:444455556666:orders"] } } }
    error_message = "SNS must send only for these topics."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[5] == { Sid = "Consumers", Effect = "Allow", Action = ["sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ReceiveMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { AWS = ["arn:aws:iam::111122223333:role/worker", "arn:aws:iam::444455556666:user/ops/jane"] } }
    error_message = "Exactly the given consumers may receive."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[6] == { Sid = "NoPurge", Effect = "Deny", Action = ["sqs:Purge*"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { AWS = ["arn:aws:iam::111122223333:role/app"] } }
    error_message = "A Deny needs no condition."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[8] == { Sid = "Service", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders", Principal = { Service = ["sns.ap-east-1.amazonaws.com"] }, Condition = { ArnLike = { "aws:SourceArn" = ["arn:aws:sns:ap-east-1:111122223333:orders"] }, StringEquals = { "aws:SourceAccount" = ["111122223333"] } } }
    error_message = "Every condition must reach the policy."
  }

  assert {
    condition     = local.policy_principals == 11 && local.policy_conditions == 8
    error_message = "Principals and conditions must be counted."
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.dlq[0].policy).Statement) == 1
    error_message = "Nobody gets access to the dead-letter queue."
  }
}

run "access_off" {
  command   = apply
  state_key = "access"

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 1 && output.arn == run.access.arn
    error_message = "The access must go, and the queue stays."
  }
}

run "china" {
  command = apply

  variables {
    kms_key_arn = "arn:aws-cn:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"
    producers   = { topic = "arn:aws-cn:sns:cn-north-1:111122223333:orders", bucket = "arn:aws-cn:s3:::shop-files", role = "arn:aws-cn:iam::111122223333:role/app" }
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 4
    error_message = "ARNs of another partition must work."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms", thresholds = { backlog = 1000 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["backlog", "dead_letter_messages", "oldest_message_age"])
    error_message = "All three alarms must exist."
  }

  assert {
    condition     = local.alarms["dead_letter_messages"].threshold == 1 && local.alarms["dead_letter_messages"].metric_name == "ApproximateNumberOfMessagesVisible" && local.alarms["dead_letter_messages"].dimensions == { QueueName = "shop-dev-orders-dlq" } && local.alarms["dead_letter_messages"].comparison_operator == "GreaterThanOrEqualToThreshold"
    error_message = "One failed message must be enough."
  }

  assert {
    condition     = local.alarms["oldest_message_age"].threshold == 172800 && local.alarms["oldest_message_age"].metric_name == "ApproximateAgeOfOldestMessage" && local.alarms["oldest_message_age"].dimensions == { QueueName = "shop-dev-orders" }
    error_message = "The age must be half of the retention."
  }

  assert {
    condition     = local.alarms["backlog"].threshold == 1000 && local.alarms["backlog"].metric_name == "ApproximateNumberOfMessagesVisible" && local.alarms["backlog"].dimensions == { QueueName = "shop-dev-orders" }
    error_message = "The backlog must use your threshold."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/SQS" && alarm.statistic == "Maximum" && alarm.treat_missing_data == "notBreaching" && alarm.period == 300 && alarm.evaluation_periods == 1])
    error_message = "An idle queue without data is fine."
  }
}

run "alarms_some" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, disabled = ["backlog", "dead_letter_messages"], thresholds = { backlog = 5, dead_letter_messages = 9, oldest_message_age = 60 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["oldest_message_age"]) && local.alarms["oldest_message_age"].threshold == 60
    error_message = "disabled must win, and a threshold must be used."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && output.arn == run.alarms.arn
    error_message = "The alarms must go, and the queue stays."
  }
}

run "longest_name" {
  command = apply

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    fifo = true
  }

  assert {
    condition     = length(aws_sqs_queue.dlq[0].name) == 80
    error_message = "71 characters must fit with both endings."
  }
}

run "bad_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "bad_name_length" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "bad_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_key" {
  command = plan

  variables {
    tags = { "a!" = "x" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "bad_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "bad_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/messages"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_content_based" {
  command = plan

  variables {
    content_based_deduplication = true
  }

  expect_failures = [var.content_based_deduplication]
}

run "bad_scope" {
  command = plan

  variables {
    fifo                = true
    deduplication_scope = "group"
  }

  expect_failures = [var.deduplication_scope]
}

run "bad_scope_standard" {
  command = plan

  variables {
    deduplication_scope = "queue"
  }

  expect_failures = [var.deduplication_scope]
}

run "bad_limit" {
  command = plan

  variables {
    fifo                  = true
    fifo_throughput_limit = "none"
  }

  expect_failures = [var.fifo_throughput_limit]
}

run "bad_limit_standard" {
  command = plan

  variables {
    fifo_throughput_limit = "perQueue"
  }

  expect_failures = [var.fifo_throughput_limit]
}

run "bad_limit_scope" {
  command = plan

  variables {
    fifo                  = true
    fifo_throughput_limit = "perMessageGroupId"
  }

  expect_failures = [var.fifo_throughput_limit]
}

run "bad_visibility_timeout_seconds_low" {
  command = plan

  variables {
    visibility_timeout_seconds = -1
  }

  expect_failures = [var.visibility_timeout_seconds]
}

run "bad_visibility_timeout_seconds_high" {
  command = plan

  variables {
    visibility_timeout_seconds = 43201
  }

  expect_failures = [var.visibility_timeout_seconds]
}

run "bad_visibility_timeout_seconds_part" {
  command = plan

  variables {
    visibility_timeout_seconds = 43200.5
  }

  expect_failures = [var.visibility_timeout_seconds]
}

run "bad_message_retention_seconds_low" {
  command = plan

  variables {
    message_retention_seconds = 59
  }

  expect_failures = [var.message_retention_seconds]
}

run "bad_message_retention_seconds_high" {
  command = plan

  variables {
    message_retention_seconds = 1209601
  }

  expect_failures = [var.message_retention_seconds]
}

run "bad_message_retention_seconds_part" {
  command = plan

  variables {
    message_retention_seconds = 1209600.5
  }

  expect_failures = [var.message_retention_seconds]
}

run "bad_delay_seconds_low" {
  command = plan

  variables {
    delay_seconds = -1
  }

  expect_failures = [var.delay_seconds]
}

run "bad_delay_seconds_high" {
  command = plan

  variables {
    delay_seconds = 901
  }

  expect_failures = [var.delay_seconds]
}

run "bad_delay_seconds_part" {
  command = plan

  variables {
    delay_seconds = 900.5
  }

  expect_failures = [var.delay_seconds]
}

run "bad_max_message_size_low" {
  command = plan

  variables {
    max_message_size = 1023
  }

  expect_failures = [var.max_message_size]
}

run "bad_max_message_size_high" {
  command = plan

  variables {
    max_message_size = 1048577
  }

  expect_failures = [var.max_message_size]
}

run "bad_max_message_size_part" {
  command = plan

  variables {
    max_message_size = 1048576.5
  }

  expect_failures = [var.max_message_size]
}

run "bad_receive_wait_time_seconds_low" {
  command = plan

  variables {
    receive_wait_time_seconds = -1
  }

  expect_failures = [var.receive_wait_time_seconds]
}

run "bad_receive_wait_time_seconds_high" {
  command = plan

  variables {
    receive_wait_time_seconds = 21
  }

  expect_failures = [var.receive_wait_time_seconds]
}

run "bad_receive_wait_time_seconds_part" {
  command = plan

  variables {
    receive_wait_time_seconds = 1.5
  }

  expect_failures = [var.receive_wait_time_seconds]
}

run "bad_kms_data_key_reuse_period_seconds_low" {
  command = plan

  variables {
    kms_data_key_reuse_period_seconds = 59
  }

  expect_failures = [var.kms_data_key_reuse_period_seconds]
}

run "bad_kms_data_key_reuse_period_seconds_high" {
  command = plan

  variables {
    kms_data_key_reuse_period_seconds = 86401
  }

  expect_failures = [var.kms_data_key_reuse_period_seconds]
}

run "bad_kms_data_key_reuse_period_seconds_part" {
  command = plan

  variables {
    kms_data_key_reuse_period_seconds = 86400.5
  }

  expect_failures = [var.kms_data_key_reuse_period_seconds]
}

run "bad_reuse_aws_key" {
  command = plan

  variables {
    encryption                        = "aws_key"
    kms_key_arn                       = null
    kms_data_key_reuse_period_seconds = 300
  }

  expect_failures = [var.kms_data_key_reuse_period_seconds]
}

run "bad_existing_arn" {
  command = plan

  variables {
    dead_letter_queue = { existing = { arn = "arn:aws:sns:us-east-1:111122223333:x" } }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_existing_null" {
  command = plan

  variables {
    dead_letter_queue = { existing = { arn = null } }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_existing_type" {
  command = plan

  variables {
    fifo              = true
    dead_letter_queue = { existing = { arn = "arn:aws:sqs:us-east-1:111122223333:x" } }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_existing_fifo" {
  command = plan

  variables {
    dead_letter_queue = { existing = { arn = "arn:aws:sqs:us-east-1:111122223333:x.fifo" } }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_receive_count_0" {
  command = plan

  variables {
    dead_letter_queue = { max_receive_count = 0 }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_receive_count_1" {
  command = plan

  variables {
    dead_letter_queue = { max_receive_count = 1001 }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_receive_count_2" {
  command = plan

  variables {
    dead_letter_queue = { max_receive_count = 1.5 }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_dead_letter_retention_0" {
  command = plan

  variables {
    dead_letter_queue = { message_retention_seconds = 59 }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_dead_letter_retention_1" {
  command = plan

  variables {
    dead_letter_queue = { message_retention_seconds = 1209601 }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_dead_letter_retention_2" {
  command = plan

  variables {
    dead_letter_queue = { message_retention_seconds = 60.5 }
  }

  expect_failures = [var.dead_letter_queue]
}

run "bad_existing_region" {
  command = plan

  variables {
    dead_letter_queue = { existing = { arn = "arn:aws:sqs:eu-west-1:111122223333:x" } }
  }

  expect_failures = [aws_sqs_queue_redrive_policy.this[0]]
}

run "bad_existing_account" {
  command = plan

  variables {
    dead_letter_queue = { existing = { arn = "arn:aws:sqs:us-east-1:444455556666:x" } }
  }

  expect_failures = [aws_sqs_queue_redrive_policy.this[0]]
}

run "bad_source_arn" {
  command = plan

  variables {
    redrive_sources = { a = "orders" }
  }

  expect_failures = [var.redrive_sources]
}

run "bad_source_count" {
  command = plan

  variables {
    redrive_sources = { for number in range(11) : "q${number}" => "arn:aws:sqs:us-east-1:111122223333:q${number}" }
  }

  expect_failures = [var.redrive_sources]
}

run "bad_source_all" {
  command = plan

  variables {
    redrive_sources = { a = "*", b = "arn:aws:sqs:us-east-1:111122223333:b" }
  }

  expect_failures = [var.redrive_sources]
}

run "bad_source_type" {
  command = plan

  variables {
    redrive_sources = { a = "arn:aws:sqs:us-east-1:111122223333:a.fifo" }
  }

  expect_failures = [var.redrive_sources]
}

run "bad_producer_arn" {
  command = plan

  variables {
    producers = { a = "arn:aws:lambda:us-east-1:111122223333:function:x" }
  }

  expect_failures = [var.producers]
}

run "bad_producer_public" {
  command = plan

  variables {
    producers = { a = "*" }
  }

  expect_failures = [var.producers]
}

run "bad_producer_s3_fifo" {
  command = plan

  variables {
    fifo      = true
    producers = { a = "arn:aws:s3:::shop-files" }
  }

  expect_failures = [var.producers]
}

run "bad_consumer_arn" {
  command = plan

  variables {
    consumers = { a = "*" }
  }

  expect_failures = [var.consumers]
}

run "bad_statement_label" {
  command = plan

  variables {
    policy_statements = { "a-b" = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_reserved_denywithouttls" {
  command = plan

  variables {
    policy_statements = { DenyWithoutTls = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_reserved_consumers" {
  command = plan

  variables {
    policy_statements = { Consumers = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_reserved_producersns" {
  command = plan

  variables {
    policy_statements = { ProducerSns = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_reserved_producers3" {
  command = plan

  variables {
    policy_statements = { ProducerS3 = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_reserved_producerevents" {
  command = plan

  variables {
    policy_statements = { ProducerEvents = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_reserved_produceriam" {
  command = plan

  variables {
    policy_statements = { ProducerIam = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_effect" {
  command = plan

  variables {
    policy_statements = { Own = { effect = "Maybe", actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_action" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sns:Publish"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_action_star" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:*"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_action_none" {
  command = plan

  variables {
    policy_statements = { Own = { actions = [], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_action_count" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:A", "sqs:B", "sqs:C", "sqs:D", "sqs:E", "sqs:F", "sqs:G", "sqs:H"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_principal_none" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_principal" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["111122223333"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_condition_values" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_condition_twice" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["1"] }, { test = "StringEquals", variable = "AWS:SourceAccount", values = ["2"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_condition" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_star" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgID", values = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_if_exists" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringEqualsIfExists", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_org_wildcard" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgID", values = ["o-*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_account_wildcard" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalAccount", values = ["????????????"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_org_like" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_path_wildcard" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-*/*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_public_path_single" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service_star" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "StringLike", variable = "aws:SourceAccount", values = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service_not" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "StringNotEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service_if_exists" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "StringEqualsIfExists", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service_null" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "Null", variable = "aws:SourceArn", values = ["true"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service_part" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:sns:us-east-1:111122223333:a", "*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "statement_scopes" {
  command = apply

  variables {
    policy_statements = {
      Paths              = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/r-ab12/*"] }] }
      PathsEqual         = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "ForAnyValue:StringEquals", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/"] }] }
      Account            = { actions = ["sqs:SendMessage"], aws_principals = ["*"], conditions = [{ test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] }] }
      SourcePaths        = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:SourceOrgPaths", values = ["o-a1b2c3d4e5/*"] }] }
      SourceOrganization = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"], conditions = [{ test = "StringEquals", variable = "aws:SourceOrgID", values = ["o-a1b2c3d4e5"] }] }
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement.Sid] == ["DenyWithoutTls", "Account", "Paths", "PathsEqual", "SourceOrganization", "SourcePaths"]
    error_message = "Each exact scope must be accepted."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.this.policy).Statement[2].Condition == { "ForAnyValue:StringLike" = { "aws:PrincipalOrgPaths" = ["o-a1b2c3d4e5/r-ab12/*"] } }
    error_message = "The path must reach the policy."
  }
}

run "bad_producer_rule_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    producers   = { a = "arn:aws:events:us-east-1:111122223333:rule/new" }
  }

  expect_failures = [var.producers]
}

run "bad_producer_bus_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    producers   = { a = "arn:aws:events:us-east-1:111122223333:event-bus/shop" }
  }

  expect_failures = [var.producers]
}

run "producers_aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    producers   = { topic = "arn:aws:sns:us-east-1:111122223333:orders", bucket = "arn:aws:s3:::shop-files" }
  }

  assert {
    condition     = length(jsondecode(aws_sqs_queue_policy.this.policy).Statement) == 3
    error_message = "SNS and S3 can send with aws_key."
  }
}

run "bad_statement_deny_all" {
  command = plan

  variables {
    policy_statements = { Own = { effect = "Deny", actions = ["sqs:*"], aws_principals = ["*"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_service_open" {
  command = plan

  variables {
    policy_statements = { Own = { actions = ["sqs:SendMessage"], service_principals = ["sns.amazonaws.com"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alarms" }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_key" {
  command = plan

  variables {
    alarms = { thresholds = { age = 1 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["age"] }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { backlog = 0 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_dead_letter" {
  command = plan

  variables {
    alarms            = { thresholds = { dead_letter_messages = 2 } }
    dead_letter_queue = { create = false }
  }

  expect_failures = [var.alarms]
}

run "bad_policy_statements_count" {
  command = plan

  variables {
    policy_statements = { for number in range(20) : "Own${number}" => { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"] } }
  }

  expect_failures = [aws_sqs_queue_policy.this]
}

run "bad_policy_principals" {
  command = plan

  variables {
    consumers = { for number in range(50) : "c${number}" => "arn:aws:iam::111122223333:role/r${number}" }
  }

  expect_failures = [aws_sqs_queue_policy.this]
}

run "bad_policy_conditions" {
  command = plan

  variables {
    policy_statements = { for number in range(10) : "Own${number}" => { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [aws_sqs_queue_policy.this]
}

run "bad_policy_size" {
  command = plan

  variables {
    consumers = { for number in range(40) : "c${number}" => "arn:aws:iam::111122223333:role/${join("", [for part in range(100) : "ab"])}${number}" }
  }

  expect_failures = [aws_sqs_queue_policy.this]
}

run "policy_limits" {
  command = apply

  variables {
    consumers         = { for number in range(48) : "c${number}" => "arn:aws:iam::111122223333:role/r${number}" }
    policy_statements = { for number in range(1) : "Own${number}" => { actions = ["sqs:SendMessage"], aws_principals = ["arn:aws:iam::111122223333:root"], conditions = [for part in range(9) : { test = "StringEquals", variable = "aws:RequestTag/${part}", values = ["x"] }] } }
  }

  assert {
    condition     = local.policy_principals == 50 && local.policy_conditions == 10
    error_message = "50 principals and 10 conditions are allowed."
  }
}

run "bad_key_state" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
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

run "bad_key_manager" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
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

run "bad_key_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "bad_key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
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

run "bad_key_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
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

run "bad_key_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "wrong_service_source_account_wildcards" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringLike", variable = "aws:SourceAccount", values = ["????????????"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_star" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_any_account" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:*:rule/x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_any_bucket" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_organization_wildcards" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringLike", variable = "aws:SourceOrgID", values = ["o-*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "service_source_account" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sqs_queue_policy.this.policy, "111122223333")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_arn" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:111122223333:rule/*"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sqs_queue_policy.this.policy, "arn:aws:events:us-east-1:111122223333:rule/*")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_bucket" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::shop-prod-uploads"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sqs_queue_policy.this.policy, "arn:aws:s3:::shop-prod-uploads")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_organization" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["sqs:SendMessage"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceOrgID", values = ["o-a1b2c3d4e5"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sqs_queue_policy.this.policy, "o-a1b2c3d4e5")
    error_message = "A service that is limited to one source must be accepted."
  }
}
