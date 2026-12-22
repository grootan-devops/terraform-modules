resource "aws_sns_topic_data_protection_policy" "this" {
  for_each = var.data_protection.create ? {
    this = local.data_protection_policy
  } : {}

  arn    = aws_sns_topic.this.arn
  policy = each.value

  lifecycle {
    precondition {
      condition     = length(each.value) <= 30720
      error_message = "The rendered data protection policy has ${length(each.value)} characters. Allowed: at most 30720. Reduce the statements or data_identifiers."
    }
  }
}
