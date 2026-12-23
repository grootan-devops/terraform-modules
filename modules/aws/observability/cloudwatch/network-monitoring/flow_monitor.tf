resource "aws_networkflowmonitor_scope" "this" {
  count = local.create_flow_scope ? 1 : 0

  dynamic "target" {
    for_each = local.flow_scope_targets

    content {
      region = coalesce(target.value.region, data.aws_region.current.region)

      target_identifier {
        target_type = "ACCOUNT"

        target_id {
          account_id = target.value.account_id
        }
      }
    }
  }

  tags = local.tags
}

resource "aws_networkflowmonitor_monitor" "this" {
  for_each = var.flow_monitors

  monitor_name = "${local.rendered_name}-${each.key}"
  scope_arn    = local.flow_scope_arn

  dynamic "local_resource" {
    for_each = each.value.local

    content {
      type       = local.flow_resource_types[local_resource.value][0]
      identifier = local_resource.value
    }
  }

  dynamic "remote_resource" {
    for_each = each.value.remote

    content {
      type       = local.flow_resource_types[remote_resource.value][0]
      identifier = remote_resource.value
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
