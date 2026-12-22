# Flow log arguments are immutable: any change replaces the flow log, with a short logging gap.
resource "aws_flow_log" "this" {
  count = var.logging.create ? 1 : 0

  vpc_id                   = aws_vpc.this.id
  traffic_type             = var.logging.traffic_type
  log_destination_type     = "cloud-watch-logs"
  log_destination          = module.flow_log_group[0].arn
  iam_role_arn             = module.flow_log_role[0].arn
  max_aggregation_interval = var.logging.max_aggregation_interval
  log_format               = var.logging.log_format

  tags = merge(local.tags, { Name = "${local.rendered_name}-flow-logs" })
}
