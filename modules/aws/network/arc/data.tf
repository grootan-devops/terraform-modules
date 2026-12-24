data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_arcregionswitch_route53_health_checks" "this" {
  for_each = local.plans_with_health_checks

  plan_arn = aws_arcregionswitch_plan.this[each.key].arn
}
