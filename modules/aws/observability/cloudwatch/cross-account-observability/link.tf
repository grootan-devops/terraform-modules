resource "aws_oam_link" "this" {
  for_each = var.links

  sink_identifier = each.value.sink_arn
  label_template  = each.value.account_label
  resource_types  = flatten([for kind in each.value.share : local.resource_types[kind]])
  tags            = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "link_configuration" {
    for_each = each.value.log_group_filter == null && each.value.metric_filter == null ? [] : [each.value]

    content {
      dynamic "log_group_configuration" {
        for_each = link_configuration.value.log_group_filter == null ? [] : [link_configuration.value.log_group_filter]

        content {
          filter = log_group_configuration.value
        }
      }

      dynamic "metric_configuration" {
        for_each = link_configuration.value.metric_filter == null ? [] : [link_configuration.value.metric_filter]

        content {
          filter = metric_configuration.value
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", each.value.sink_arn)[3] == data.aws_region.current.region
      error_message = "links[\"${each.key}\"].sink_arn is in Region ${split(":", each.value.sink_arn)[3]}, but the provider uses ${data.aws_region.current.region}. A link works only inside one Region. Call the module once for each Region."
    }

    precondition {
      condition     = split(":", each.value.sink_arn)[4] != data.aws_caller_identity.current.account_id
      error_message = "links[\"${each.key}\"].sink_arn is a sink of this account ${data.aws_caller_identity.current.account_id}. Links belong in the accounts that share their data, not in the monitoring account."
    }
  }
}
