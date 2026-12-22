resource "aws_config_config_rule" "this" {
  for_each = var.rules

  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description
  tags        = local.tags

  source {
    owner             = "AWS"
    source_identifier = each.value.identifier
  }

  input_parameters = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null

  dynamic "scope" {
    for_each = length(each.value.resource_types) > 0 ? [each.value.resource_types] : []

    content {
      compliance_resource_types = scope.value
    }
  }

  # Rules evaluate only once recording has started.
  depends_on = [aws_config_configuration_recorder_status.this]
}
