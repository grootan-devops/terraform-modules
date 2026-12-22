resource "aws_lambda_permission" "this" {
  for_each = local.lambda_targets

  statement_id   = "AllowElb-${local.target_group_names[each.value.target_group_key]}"
  action         = "lambda:InvokeFunction"
  function_name  = each.value.function_arn
  qualifier      = each.value.qualifier
  principal      = "elasticloadbalancing.amazonaws.com"
  source_arn     = aws_lb_target_group.this[each.value.target_group_key].arn
  source_account = data.aws_caller_identity.current.account_id
}
