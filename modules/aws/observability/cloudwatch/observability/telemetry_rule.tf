resource "aws_observabilityadmin_telemetry_rule" "this" {
  for_each = var.rules

  rule_name = local.rule_names[each.key]
  tags      = local.tags

  # AWS rejects a rule until telemetry evaluation runs in the account. When this module does not
  # create the evaluation, the caller must have enabled it already.
  depends_on = [aws_observabilityadmin_telemetry_evaluation.this]

  rule {
    telemetry_type         = each.value.telemetry_type
    resource_type          = each.value.resource_type
    telemetry_source_types = length(each.value.telemetry_source_types) > 0 ? each.value.telemetry_source_types : null
    all_regions            = each.value.all_regions ? true : null
    regions                = length(each.value.regions) > 0 ? sort(tolist(each.value.regions)) : null
    allow_field_updates    = each.value.allow_field_updates ? true : null
    scope                  = each.value.scope
    selection_criteria     = each.value.selection_criteria

    dynamic "destination_configuration" {
      for_each = each.value.destination == null ? [] : [each.value.destination]
      content {
        destination_type    = destination_configuration.value.destination_type
        destination_pattern = destination_configuration.value.destination_pattern
        retention_in_days   = destination_configuration.value.retention_in_days
      }
    }
  }
}
