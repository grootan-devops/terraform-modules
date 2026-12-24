locals {
  role_arn    = var.role == null ? module.role[0].arn : var.role.arn
  policy_arns = concat(["arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"], var.managed_policy_arns)
}
