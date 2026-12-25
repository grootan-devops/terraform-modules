resource "aws_ecs_account_setting_default" "this" {
  for_each = local.settings

  name  = each.key
  value = each.value

  lifecycle {
    precondition {
      condition     = each.key != "fargateFIPSMode" || each.value == "disabled" || data.aws_partition.current.partition == "aws-us-gov"
      error_message = "${local.rendered_name}: fargate_fips = true works only in the AWS GovCloud (US) Regions. This account is in the partition ${data.aws_partition.current.partition}."
    }
  }
}
