# Central configuration policies and their associations run in the delegated administrator account,
# in the home Region, after the organization uses CENTRAL configuration.
resource "aws_securityhub_configuration_policy" "this" {
  for_each = var.organization.configuration_policies

  name        = each.key
  description = each.value.description

  configuration_policy {
    service_enabled       = each.value.service_enabled
    enabled_standard_arns = each.value.service_enabled ? each.value.enabled_standard_arns : null

    dynamic "security_controls_configuration" {
      for_each = each.value.service_enabled ? [each.value] : []

      content {
        enabled_control_identifiers  = security_controls_configuration.value.enabled_control_identifiers
        disabled_control_identifiers = security_controls_configuration.value.disabled_control_identifiers
      }
    }
  }

  depends_on = [aws_securityhub_organization_configuration.this]
}

resource "aws_securityhub_configuration_policy_association" "this" {
  for_each = var.organization.policy_associations

  # A configuration_policies key resolves to that policy's UUID. A policy ARN is sent as its UUID: the
  # provider reads policy_id back as the UUID, so an ARN would show a change on every plan. Any other
  # value (a UUID or SELF_MANAGED_SECURITY_HUB) is passed through.
  target_id = each.key
  policy_id = lookup(local.configuration_policy_ids, each.value, startswith(each.value, "arn:") ? regex("[^/]+$", each.value) : each.value)

  depends_on = [aws_securityhub_organization_configuration.this]
}
