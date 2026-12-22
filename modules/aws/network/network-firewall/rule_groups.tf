resource "aws_networkfirewall_rule_group" "this" {
  for_each = var.rule_groups

  name        = local.rule_group_names[each.key]
  description = each.value.description
  type        = each.value.type
  capacity    = each.value.capacity

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = data.aws_kms_key.this.arn
  }

  rule_group {
    dynamic "rule_variables" {
      for_each = each.value.type == "STATEFUL" && length(each.value.ip_sets) + length(each.value.port_sets) > 0 ? [each.value] : []

      content {
        dynamic "ip_sets" {
          for_each = rule_variables.value.ip_sets

          content {
            key = ip_sets.key

            ip_set {
              definition = ip_sets.value
            }
          }
        }

        dynamic "port_sets" {
          for_each = rule_variables.value.port_sets

          content {
            key = port_sets.key

            port_set {
              definition = port_sets.value
            }
          }
        }
      }
    }

    rules_source {
      rules_string = each.value.rules_string

      dynamic "rules_source_list" {
        for_each = each.value.domain_list == null ? [] : [each.value.domain_list]

        content {
          generated_rules_type = rules_source_list.value.generated_rules_type
          target_types         = rules_source_list.value.target_types
          targets              = rules_source_list.value.targets
        }
      }

      dynamic "stateful_rule" {
        for_each = each.value.stateful_rules == null ? [] : each.value.stateful_rules

        content {
          action = stateful_rule.value.action

          header {
            protocol         = stateful_rule.value.protocol
            source           = stateful_rule.value.source
            source_port      = stateful_rule.value.source_port
            direction        = stateful_rule.value.direction
            destination      = stateful_rule.value.destination
            destination_port = stateful_rule.value.destination_port
          }

          rule_option {
            keyword  = "sid"
            settings = [tostring(stateful_rule.value.sid)]
          }

          dynamic "rule_option" {
            for_each = stateful_rule.value.rule_options

            content {
              keyword  = rule_option.key
              settings = length(rule_option.value) > 0 ? rule_option.value : null
            }
          }
        }
      }

      dynamic "stateless_rules_and_custom_actions" {
        for_each = each.value.stateless_rules == null ? [] : [each.value.stateless_rules]

        content {
          dynamic "stateless_rule" {
            for_each = stateless_rules_and_custom_actions.value

            content {
              priority = stateless_rule.value.priority

              rule_definition {
                actions = [stateless_rule.value.action]

                match_attributes {
                  protocols = length(stateless_rule.value.protocols) > 0 ? stateless_rule.value.protocols : null

                  dynamic "source" {
                    for_each = stateless_rule.value.sources

                    content {
                      address_definition = source.value
                    }
                  }

                  dynamic "destination" {
                    for_each = stateless_rule.value.destinations

                    content {
                      address_definition = destination.value
                    }
                  }

                  dynamic "source_port" {
                    for_each = stateless_rule.value.source_ports

                    content {
                      from_port = source_port.value.from_port
                      to_port   = source_port.value.to_port
                    }
                  }

                  dynamic "destination_port" {
                    for_each = stateless_rule.value.destination_ports

                    content {
                      from_port = destination_port.value.from_port
                      to_port   = destination_port.value.to_port
                    }
                  }

                  dynamic "tcp_flag" {
                    for_each = stateless_rule.value.tcp_flags

                    content {
                      flags = tcp_flag.value.flags
                      masks = length(tcp_flag.value.masks) > 0 ? tcp_flag.value.masks : null
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    dynamic "stateful_rule_options" {
      for_each = each.value.type == "STATEFUL" ? [var.policy.stateful_rule_order] : []

      content {
        rule_order = stateful_rule_options.value
      }
    }
  }

  tags = merge(local.tags, { Name = local.rule_group_names[each.key] })

  lifecycle {
    create_before_destroy = true
  }
}
