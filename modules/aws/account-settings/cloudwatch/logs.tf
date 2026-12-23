resource "aws_cloudwatch_log_account_policy" "this" {
  for_each = var.log_policies

  policy_name        = "${local.rendered_name}-${each.key}"
  policy_type        = each.value.type
  policy_document    = each.value.document
  selection_criteria = each.value.selection_criteria
  scope              = "ALL"
}

resource "aws_cloudwatch_log_storage_tier_policy" "this" {
  count = var.log_storage_tier == null ? 0 : 1

  storage_tier = var.log_storage_tier
}
