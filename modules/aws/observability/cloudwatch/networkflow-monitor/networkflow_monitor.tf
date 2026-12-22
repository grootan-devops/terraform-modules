resource "aws_networkflowmonitor_monitor" "this" {
  scope_arn    = var.scope_arn
  monitor_name = local.rendered_name

  dynamic "local_resource" {
    for_each = var.local_resources

    content {
      type       = local_resource.value.type
      identifier = local_resource.value.identifier
    }
  }

  dynamic "remote_resource" {
    for_each = var.remote_resources

    content {
      type       = remote_resource.value.type
      identifier = remote_resource.value.identifier
    }
  }

  tags = local.tags
}
