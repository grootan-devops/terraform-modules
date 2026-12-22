resource "aws_cloudwatch_log_group" "this" {
  for_each = local.cloudwatch_log_destinations

  name              = "/aws/network-firewall/${local.rendered_name}/${lower(each.key)}"
  retention_in_days = var.logging.retention_in_days
  kms_key_id        = data.aws_kms_key.this.arn

  tags = merge(local.tags, { Name = "${local.rendered_name}-${lower(each.key)}" })
}

resource "aws_networkfirewall_logging_configuration" "this" {
  for_each = var.logging.create ? toset(["this"]) : toset([])

  firewall_arn                = aws_networkfirewall_firewall.this.arn
  enable_monitoring_dashboard = var.logging.enable_monitoring_dashboard

  logging_configuration {
    dynamic "log_destination_config" {
      for_each = var.logging.destinations

      content {
        log_type             = log_destination_config.key
        log_destination_type = log_destination_config.value.type
        log_destination      = local.log_destinations[log_destination_config.key]
      }
    }
  }
}
