resource "aws_cloudwatch_log_resource_policy" "this" {
  count = length(var.producers) > 0 ? 1 : 0

  resource_arn    = aws_cloudwatch_log_group.this.arn
  policy_document = local.resource_policy_json

  lifecycle {
    precondition {
      condition     = length(local.resource_policy_json) <= 51200
      error_message = "The producers resource policy renders to ${length(local.resource_policy_json)} characters; PutResourcePolicy allows at most 51200. Reduce producers, source_accounts or source_arns."
    }
  }
}
