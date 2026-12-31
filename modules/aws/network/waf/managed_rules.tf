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

      dynamic "scope_down_statement" {
        for_each = length(each.value.paths) == 0 ? [] : [local.scope_patterns[each.key]]

        content {
          regex_match_statement {
            regex_string = scope_down_statement.value

            field_to_match {
              uri_path {}
            }

            text_transformation {
              priority = 0
              type     = "LOWERCASE"
            }
          }
        }
      }

      dynamic "scope_down_statement" {
        for_each = length(each.value.except_paths) == 0 ? [] : [local.scope_patterns[each.key]]

        content {
          not_statement {
            statement {
              regex_match_statement {
                regex_string = scope_down_statement.value

                field_to_match {
                  uri_path {}
                }

                text_transformation {
                  priority = 0
                  type     = "LOWERCASE"
                }
              }
            }
          }
        }
      }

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
        for_each = each.key == "anti_ddos" ? [each.value.anti_ddos != null ? each.value.anti_ddos : local.anti_ddos_defaults] : []

        content {
          aws_managed_rules_anti_ddos_rule_set {
            sensitivity_to_block = managed_rule_group_configs.value.block_sensitivity

            client_side_action_config {
              challenge {
                usage_of_action = managed_rule_group_configs.value.challenge ? "ENABLED" : "DISABLED"
                sensitivity     = managed_rule_group_configs.value.challenge ? managed_rule_group_configs.value.challenge_sensitivity : null

                dynamic "exempt_uri_regular_expression" {
                  for_each = managed_rule_group_configs.value.challenge ? managed_rule_group_configs.value.challenge_exempt : []

                  content {
                    regex_string = exempt_uri_regular_expression.value
                  }
                }
              }
            }
          }
        }
      }

      dynamic "managed_rule_group_configs" {
        for_each = each.key == "account_takeover" ? each.value.login[*] : []

        content {
          aws_managed_rules_atp_rule_set {
            login_path           = managed_rule_group_configs.value.path
            enable_regex_in_path = managed_rule_group_configs.value.regex

            request_inspection {
              payload_type = managed_rule_group_configs.value.payload

              username_field {
                identifier = managed_rule_group_configs.value.username_field
              }

              password_field {
                identifier = managed_rule_group_configs.value.password_field
              }
            }

            dynamic "response_inspection" {
              for_each = managed_rule_group_configs.value.response[*]

              content {
                dynamic "status_code" {
                  for_each = length(response_inspection.value.success_codes) == 0 ? [] : [response_inspection.value]

                  content {
                    success_codes = status_code.value.success_codes
                    failure_codes = status_code.value.failure_codes
                  }
                }

                dynamic "body_contains" {
                  for_each = length(response_inspection.value.success_texts) == 0 ? [] : [response_inspection.value]

                  content {
                    success_strings = body_contains.value.success_texts
                    failure_strings = body_contains.value.failure_texts
                  }
                }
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
            enable_regex_in_path   = managed_rule_group_configs.value.regex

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

              dynamic "address_fields" {
                for_each = length(managed_rule_group_configs.value.address_fields) == 0 ? [] : [managed_rule_group_configs.value.address_fields]

                content {
                  identifiers = address_fields.value
                }
              }

              dynamic "phone_number_fields" {
                for_each = length(managed_rule_group_configs.value.phone_fields) == 0 ? [] : [managed_rule_group_configs.value.phone_fields]

                content {
                  identifiers = phone_number_fields.value
                }
              }
            }

            dynamic "response_inspection" {
              for_each = managed_rule_group_configs.value.response[*]

              content {
                dynamic "status_code" {
                  for_each = length(response_inspection.value.success_codes) == 0 ? [] : [response_inspection.value]

                  content {
                    success_codes = status_code.value.success_codes
                    failure_codes = status_code.value.failure_codes
                  }
                }

                dynamic "body_contains" {
                  for_each = length(response_inspection.value.success_texts) == 0 ? [] : [response_inspection.value]

                  content {
                    success_strings = body_contains.value.success_texts
                    failure_strings = body_contains.value.failure_texts
                  }
                }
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
