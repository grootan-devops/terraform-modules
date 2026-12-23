resource "aws_resiliencehubv2_system" "this" {
  for_each = var.systems

  name            = "${local.rendered_name}-${each.key}"
  description     = each.value.description
  kms_key_id      = local.kms_key_arn
  sharing_enabled = each.value.share_with_other_accounts
  tags            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_resiliencehubv2_user_journey" "this" {
  for_each = local.journeys

  system_arn  = aws_resiliencehubv2_system.this[each.value.system].arn
  name        = each.value.name
  description = each.value.description
  policy_arn  = each.value.policy == null ? null : lookup(local.policy_arns, each.value.policy, each.value.policy)
}
