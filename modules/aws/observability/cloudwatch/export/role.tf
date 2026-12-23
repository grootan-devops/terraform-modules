module "role" {
  source   = "../../../security/iam/role"
  for_each = { for key, stream in var.metric_streams : key => stream if stream.role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-export-${each.key}-stream-${data.aws_region.current.region}"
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
