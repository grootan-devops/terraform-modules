# Complete prod example. Every input variable of the module is set explicitly, on one of
# two queues:
#   orders_queue   FIFO queue. Producers from SNS, EventBridge and an app role; two
#                  consumers; a cross-account statement; module-created KMS key; alarms
#                  with an SNS topic and a tuned threshold; caller tags.
#   uploads_queue  Standard queue fed by S3 event notifications (S3 cannot send to FIFO
#                  queues). Caller-owned KMS key; alarm on the DLQ only.
# Two switches are shown at their on-path values because one queue cannot turn them off:
# Alarms are off by default and kms.create = false (SQS-owned encryption) is shown on a
# third queue, not here.
#
# The SNS topics, EventBridge rule, IAM roles, bucket and KMS key stand in for resources
# that other modules own in a real stack; this module takes their ARNs as contracts.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"

  # Organization tags belong here, not in the module (standard 3.6).
  default_tags {
    tags = {
      CostCenter = "payments"
    }
  }
}

data "aws_caller_identity" "current" {}

###############################################################################
# Stand-ins for resources owned elsewhere
###############################################################################

resource "aws_sns_topic" "alerts" {
  name = "core-prod-alerts"
}

resource "aws_sns_topic" "order_events" {
  name                        = "core-prod-order-events.fifo"
  fifo_topic                  = true
  content_based_deduplication = true
}

resource "aws_cloudwatch_event_rule" "nightly_reconcile" {
  name                = "core-prod-nightly-reconcile"
  schedule_expression = "cron(0 2 * * ? *)"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "ecs_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# Lambda consumer.
resource "aws_iam_role" "worker" {
  name               = "core-prod-orders-worker"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# ECS consumer.
resource "aws_iam_role" "reporting" {
  name               = "core-prod-orders-reporting"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

# Application role that sends orders to the queue directly.
resource "aws_iam_role" "api" {
  name               = "core-prod-orders-api"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

# Platform role that administers the key the module creates.
resource "aws_iam_role" "platform_admin" {
  name               = "core-prod-platform-admin"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume.json
}

resource "aws_s3_bucket" "uploads" {
  # Bucket names are global. Use your own name in a real account.
  bucket = "core-prod-orders-uploads"
}

# Existing customer managed key for uploads_queue. The module reads it and does not change
# its policy, so this policy must let S3 encrypt and decrypt for the bucket.
resource "aws_kms_key" "uploads" {
  description         = "Uploads queue and bucket notifications"
  enable_key_rotation = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AccountRootAdministration"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowS3ToEncryptNotifications"
        Effect    = "Allow"
        Principal = { Service = "s3.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = "*"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
    ]
  })
}

###############################################################################
# The module: orders_queue (FIFO, every input set)
###############################################################################

module "orders_queue" {
  source = "../.."

  application = "core"
  environment = "prod"
  name        = "orders"

  queue = {
    fifo_queue                  = true
    content_based_deduplication = true
    deduplication_scope         = "messageGroup"
    fifo_throughput_limit       = "perMessageGroupId"
    # Lambda guidance: at least 6x the function timeout (here a 30 s function).
    visibility_timeout_seconds        = 180
    message_retention_seconds         = 345600
    max_message_size                  = 262144
    delay_seconds                     = 0
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 300
  }

  dlq = {
    max_receive_count         = 5
    message_retention_seconds = 1209600
  }

  producers = {
    order_events      = aws_sns_topic.order_events.arn
    nightly_reconcile = aws_cloudwatch_event_rule.nightly_reconcile.arn
    api               = aws_iam_role.api.arn
  }

  # Statement for a role in another account that only reads the queue. Written as-is.
  queue_policy_statements = [
    {
      sid    = "PartnerReadOrders"
      effect = "Allow"
      principal = {
        type        = "AWS"
        identifiers = ["arn:aws:iam::210987654321:role/partner-reader"]
      }
      actions = [
        "sqs:ReceiveMessage",
        "sqs:DeleteMessage",
        "sqs:GetQueueAttributes",
      ]
      condition = {
        IpAddress = {
          "aws:SourceIp" = ["10.0.0.0/8"]
        }
      }
    },
  ]

  event_sources = {
    worker    = aws_iam_role.worker.arn
    reporting = aws_iam_role.reporting.arn
  }

  kms = {
    # null: the module creates the key, with rotation, a key policy and an alias.
    create                  = true
    key_id                  = null
    administrator_arns      = [aws_iam_role.platform_admin.arn]
    deletion_window_in_days = 30
  }

  alarms = {
    create        = true
    sns_topic_arn = aws_sns_topic.alerts.arn
    disabled      = []
    thresholds = {
      dlq_visible_messages     = 0
      queue_oldest_message_age = 450
    }
  }

  tags = {
    Team = "orders"
  }
}

###############################################################################
# The module: uploads_queue (standard queue, caller-owned key)
###############################################################################

module "uploads_queue" {
  source = "../.."

  application = "core"
  environment = "prod"
  name        = "uploads"

  # Standard queue: the FIFO settings are not allowed here and are left unset.
  queue = {
    visibility_timeout_seconds        = 120
    message_retention_seconds         = 604800
    max_message_size                  = 262144
    delay_seconds                     = 0
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 300
  }

  dlq = {
    max_receive_count         = 10
    message_retention_seconds = 1209600
  }

  producers = {
    uploads_bucket = aws_s3_bucket.uploads.arn
  }

  queue_policy_statements = []

  event_sources = {}

  kms = {
    create                  = true
    key_id                  = aws_kms_key.uploads.key_id
    administrator_arns      = []
    deletion_window_in_days = 30
  }

  alarms = {
    create        = true
    sns_topic_arn = aws_sns_topic.alerts.arn
    # Skip the oldest-message alarm on this queue; the DLQ alarm stays on.
    disabled   = ["queue_oldest_message_age"]
    thresholds = {}
  }


  tags = {
    Team = "orders"
  }
}

###############################################################################
# Wiring that stays with the caller
###############################################################################

resource "aws_s3_bucket_notification" "uploads" {
  # S3 tests the queue policy when it is created, so wait for the whole module.
  depends_on = [module.uploads_queue]

  bucket = aws_s3_bucket.uploads.id

  queue {
    queue_arn = module.uploads_queue.arn
    events    = ["s3:ObjectCreated:*"]
  }
}

resource "aws_sns_topic_subscription" "orders" {
  topic_arn            = aws_sns_topic.order_events.arn
  protocol             = "sqs"
  endpoint             = module.orders_queue.arn
  raw_message_delivery = true
}

resource "aws_cloudwatch_event_target" "orders" {
  rule = aws_cloudwatch_event_rule.nightly_reconcile.name
  arn  = module.orders_queue.arn

  sqs_target {
    message_group_id = "reconcile"
  }
}
