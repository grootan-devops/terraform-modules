resource "aws_networkfirewall_firewall_policy" "this" {
  name        = local.policy_name
  description = var.policy.description

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = data.aws_kms_key.this.arn
  }

  firewall_policy {
    stateless_default_actions          = [var.policy.stateless_default_action]
    stateless_fragment_default_actions = [var.policy.stateless_fragment_default_action]
    stateful_default_actions           = var.policy.stateful_rule_order == "STRICT_ORDER" && length(var.policy.stateful_default_actions) > 0 ? var.policy.stateful_default_actions : null
    tls_inspection_configuration_arn   = var.policy.tls_inspection_configuration_arn

    stateful_engine_options {
      rule_order              = var.policy.stateful_rule_order
      stream_exception_policy = var.policy.stream_exception_policy

      flow_timeouts {
        tcp_idle_timeout_seconds = var.policy.tcp_idle_timeout_seconds
      }
    }

    dynamic "policy_variables" {
      for_each = length(var.policy.home_net_cidrs) > 0 ? [var.policy.home_net_cidrs] : []

      content {
        rule_variables {
          key = "HOME_NET"

          ip_set {
            definition = policy_variables.value
          }
        }
      }
    }

    dynamic "stateless_rule_group_reference" {
      for_each = local.stateless_rule_group_references

      content {
        priority     = stateless_rule_group_reference.value.priority
        resource_arn = stateless_rule_group_reference.value.arn
      }
    }

    dynamic "stateful_rule_group_reference" {
      for_each = local.stateful_rule_group_references

      content {
        priority     = stateful_rule_group_reference.value.priority
        resource_arn = stateful_rule_group_reference.value.arn

        dynamic "override" {
          for_each = stateful_rule_group_reference.value.override_action == null ? [] : [stateful_rule_group_reference.value.override_action]

          content {
            action = override.value
          }
        }
      }
    }
  }

  tags = merge(local.tags, { Name = local.policy_name })
}
