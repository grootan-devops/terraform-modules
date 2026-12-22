resource "aws_kinesis_resource_policy" "stream" {
  for_each = local.stream_policy_needed ? toset(["this"]) : toset([])

  resource_arn = aws_kinesis_stream.this.arn
  policy       = local.stream_policy_json

  lifecycle {
    precondition {
      condition = alltrue([
        for arn in local.role_arns : split(":", arn)[1] == data.aws_partition.current.partition && split(":", arn)[4] == data.aws_caller_identity.current.account_id
      ])
      error_message = "Role ARNs must be in account ${data.aws_caller_identity.current.account_id} and partition ${data.aws_partition.current.partition} (same-account access only). Offending: ${join(", ", [
        for arn in local.role_arns : arn if !(split(":", arn)[1] == data.aws_partition.current.partition && split(":", arn)[4] == data.aws_caller_identity.current.account_id)
      ])}."
    }

    precondition {
      condition     = length(local.stream_policy_json) <= 20480
      error_message = "The stream resource policy is ${length(local.stream_policy_json)} bytes. Allowed: at most 20480 bytes. Use fewer roles in producer_role_arns, consumer_role_arns and consumers role_arns, or shorter role paths."
    }
  }
}

resource "aws_kinesis_resource_policy" "consumer" {
  for_each = local.consumer_resource_policy_json

  resource_arn = aws_kinesis_stream_consumer.this[each.key].arn
  policy       = each.value

  lifecycle {
    precondition {
      condition     = length(each.value) <= 20480
      error_message = "The resource policy of consumer ${each.key} is ${length(each.value)} bytes. Allowed: at most 20480 bytes. Use fewer roles in consumers.${each.key}.role_arns, or shorter role paths."
    }
  }
}
