resource "aws_cloudwatch_log_data_protection_policy" "this" {
  count = var.data_protection.create ? 1 : 0

  log_group_name  = aws_cloudwatch_log_group.this.name
  policy_document = data.aws_cloudwatch_log_data_protection_policy_document.this[0].json

  lifecycle {
    precondition {
      condition     = length(data.aws_cloudwatch_log_data_protection_policy_document.this[0].json) <= 30720
      error_message = "The data_protection policy renders to ${length(data.aws_cloudwatch_log_data_protection_policy_document.this[0].json)} characters; PutDataProtectionPolicy allows at most 30720. Reduce data_identifiers or custom_data_identifiers."
    }
  }
}
