resource "aws_oam_link" "this" {
  for_each = local.link_set

  sink_identifier = var.link.sink_arn
  resource_types  = var.link.resource_types
  label_template  = var.link.label_template
  tags            = local.tags

  dynamic "link_configuration" {
    for_each = local.link_configuration_enabled ? [1] : []

    content {
      dynamic "log_group_configuration" {
        for_each = var.link.log_group_filter != null ? [1] : []

        content {
          filter = var.link.log_group_filter
        }
      }

      dynamic "metric_configuration" {
        for_each = var.link.metric_filter != null ? [1] : []

        content {
          filter = var.link.metric_filter
        }
      }
    }
  }
}
