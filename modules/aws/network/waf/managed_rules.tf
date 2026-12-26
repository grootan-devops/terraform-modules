resource "aws_wafv2_web_acl_rule" "managed" {
  for_each = var.managed_rules

  name        = replace(each.key, "_", "-")
  priority    = local.managed_rule_sets[each.key].priority
  web_acl_arn = aws_wafv2_web_acl.this.arn

  override_action {
    dynamic "none" {
      for_each = each.value.count_only ? [] : [true]
      content {}
    }

    dynamic "count" {
      for_each = each.value.count_only ? [true] : []
      content {}
    }
  }

  statement {
    managed_rule_group_statement {
      name        = local.managed_rule_sets[each.key].name
      vendor_name = "AWS"
      version     = each.value.version

      dynamic "rule_action_override" {
        for_each = local.managed_actions[each.key]

        content {
          name = rule_action_override.key

          action_to_use {
            dynamic "allow" {
              for_each = rule_action_override.value == "allow" ? [true] : []
              content {}
            }

            dynamic "block" {
              for_each = rule_action_override.value == "block" ? [true] : []
              content {}
            }

            dynamic "captcha" {
              for_each = rule_action_override.value == "captcha" ? [true] : []
              content {}
            }

            dynamic "challenge" {
              for_each = rule_action_override.value == "challenge" ? [true] : []
              content {}
            }

            dynamic "count" {
              for_each = rule_action_override.value == "count" ? [true] : []
              content {}
            }
          }
        }
      }

      dynamic "managed_rule_group_configs" {
        for_each = each.key == "bot_control" ? [each.value.bot_control != null ? each.value.bot_control : { level = "COMMON", machine_learning = true }] : []

        content {
          aws_managed_rules_bot_control_rule_set {
            inspection_level        = managed_rule_group_configs.value.level
            enable_machine_learning = managed_rule_group_configs.value.level == "TARGETED" ? managed_rule_group_configs.value.machine_learning : null
          }
        }
      }

      dynamic "managed_rule_group_configs" {
        for_each = each.key == "anti_ddos" ? [each.value.anti_ddos != null ? each.value.anti_ddos : { block_sensitivity = "LOW", challenge = true, challenge_sensitivity = "HIGH" }] : []

        content {
          aws_managed_rules_anti_ddos_rule_set {
            sensitivity_to_block = managed_rule_group_configs.value.block_sensitivity

            client_side_action_config {
              challenge {
                usage_of_action = managed_rule_group_configs.value.challenge ? "ENABLED" : "DISABLED"
                sensitivity     = managed_rule_group_configs.value.challenge ? managed_rule_group_configs.value.challenge_sensitivity : null
              }
            }
          }
        }
      }

      dynamic "managed_rule_group_configs" {
        for_each = each.key == "account_takeover" ? each.value.login[*] : []

        content {
          aws_managed_rules_atp_rule_set {
            login_path = managed_rule_group_configs.value.path

            request_inspection {
              payload_type = managed_rule_group_configs.value.payload

              username_field {
                identifier = managed_rule_group_configs.value.username_field
              }

              password_field {
                identifier = managed_rule_group_configs.value.password_field
              }
            }
          }
        }
      }

      dynamic "managed_rule_group_configs" {
        for_each = each.key == "account_creation" ? each.value.login[*] : []

        content {
          aws_managed_rules_acfp_rule_set {
            creation_path          = managed_rule_group_configs.value.path
            registration_page_path = managed_rule_group_configs.value.registration_page

            request_inspection {
              payload_type = managed_rule_group_configs.value.payload

              username_field {
                identifier = managed_rule_group_configs.value.username_field
              }

              password_field {
                identifier = managed_rule_group_configs.value.password_field
              }

              email_field {
                identifier = managed_rule_group_configs.value.email_field
              }
            }
          }
        }
      }
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = replace(each.key, "_", "-")
    sampled_requests_enabled   = true
  }
}
