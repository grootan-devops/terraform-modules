module "role" {
  source   = "../../../security/iam/role"
  for_each = var.metric_streams

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-${each.key}-stream"
  tags                     = var.tags
  description              = "Lets the CloudWatch metric stream ${local.stream_names[each.key]} write to its Firehose stream."
  trusted_services         = ["streams.metrics.cloudwatch.amazonaws.com"]
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = each.value.permissions_boundary_arn

  inline_policies = {
    firehose = {
      statements = local.stream_statements[each.key]
    }
  }
}
