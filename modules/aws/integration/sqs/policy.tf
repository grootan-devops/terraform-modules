resource "aws_sqs_queue_policy" "this" {
  queue_url = aws_sqs_queue.this.url
  policy    = local.queue_policy

  lifecycle {
    precondition {
      condition     = length(local.queue_policy) <= 8192
      error_message = "The policy of the queue has ${length(local.queue_policy)} characters. AWS allows 8,192."
    }

    precondition {
      condition     = length(jsondecode(local.queue_policy).Statement) <= 20
      error_message = "The policy of the queue has ${length(jsondecode(local.queue_policy).Statement)} statements. AWS allows 20: one for TLS, one for each kind of producer, one for the consumers, and policy_statements."
    }

    precondition {
      condition     = local.policy_principals <= 50
      error_message = "The policy of the queue names ${local.policy_principals} principals. AWS allows 50. Name an account or, in policy_statements, the organization in place of single roles."
    }

    precondition {
      condition     = local.policy_conditions <= 10
      error_message = "The policy of the queue has ${local.policy_conditions} conditions. AWS allows 10: one for TLS, one or two for each kind of AWS service in producers, and those of policy_statements."
    }
  }
}

resource "aws_sqs_queue_redrive_allow_policy" "this" {
  queue_url = aws_sqs_queue.this.url

  redrive_allow_policy = (
    length(var.redrive_sources) == 0 ? jsonencode({ redrivePermission = "denyAll" }) :
    contains(values(var.redrive_sources), "*") ? jsonencode({ redrivePermission = "allowAll" }) :
    jsonencode({ redrivePermission = "byQueue", sourceQueueArns = sort(distinct(values(var.redrive_sources))) })
  )
}
