resource "aws_mailmanager_rule_set" "this" {
  name = local.rendered_name
  tags = local.tags

  dynamic "rule" {
    for_each = local.rules

    content {
      name = rule.value.name

      dynamic "condition" {
        for_each = rule.value.checks["conditions"]

        content {
          dynamic "string_expression" {
            for_each = contains(["string", "header", "certificate"], condition.value.kind) ? [condition.value] : []

            content {
              operator = string_expression.value.operator
              values   = string_expression.value.values

              evaluate {
                attribute                    = string_expression.value.kind == "string" ? string_expression.value.property : null
                mime_header_attribute        = string_expression.value.kind == "header" ? string_expression.value.property : null
                client_certificate_attribute = string_expression.value.kind == "certificate" ? string_expression.value.property : null
              }
            }
          }

          dynamic "verdict_expression" {
            for_each = condition.value.kind == "verdict" ? [condition.value] : []

            content {
              operator = verdict_expression.value.operator
              values   = verdict_expression.value.values

              evaluate {
                attribute = verdict_expression.value.property
              }
            }
          }

          dynamic "dmarc_expression" {
            for_each = condition.value.kind == "dmarc" ? [condition.value] : []

            content {
              operator = dmarc_expression.value.operator
              values   = dmarc_expression.value.values
            }
          }

          dynamic "ip_expression" {
            for_each = condition.value.kind == "ip" ? [condition.value] : []

            content {
              operator = ip_expression.value.operator
              values   = ip_expression.value.values

              evaluate {
                attribute = ip_expression.value.property
              }
            }
          }

          dynamic "number_expression" {
            for_each = condition.value.kind == "number" ? [condition.value] : []

            content {
              operator = number_expression.value.operator
              value    = tonumber(number_expression.value.values[0])

              evaluate {
                attribute = number_expression.value.property
              }
            }
          }

          dynamic "boolean_expression" {
            for_each = contains(["boolean", "list"], condition.value.kind) ? [condition.value] : []

            content {
              operator = contains(["true", "IN_ADDRESS_LIST"], boolean_expression.value.kind == "list" ? boolean_expression.value.operator : boolean_expression.value.values[0]) ? "IS_TRUE" : "IS_FALSE"

              evaluate {
                attribute = boolean_expression.value.kind == "list" ? null : boolean_expression.value.property

                dynamic "is_in_address_list" {
                  for_each = boolean_expression.value.kind == "list" ? [boolean_expression.value] : []

                  content {
                    address_lists = is_in_address_list.value.values
                    attribute     = is_in_address_list.value.property
                  }
                }
              }
            }
          }
        }
      }

      dynamic "unless" {
        for_each = rule.value.checks["unless"]

        content {
          dynamic "string_expression" {
            for_each = contains(["string", "header", "certificate"], unless.value.kind) ? [unless.value] : []

            content {
              operator = string_expression.value.operator
              values   = string_expression.value.values

              evaluate {
                attribute                    = string_expression.value.kind == "string" ? string_expression.value.property : null
                mime_header_attribute        = string_expression.value.kind == "header" ? string_expression.value.property : null
                client_certificate_attribute = string_expression.value.kind == "certificate" ? string_expression.value.property : null
              }
            }
          }

          dynamic "verdict_expression" {
            for_each = unless.value.kind == "verdict" ? [unless.value] : []

            content {
              operator = verdict_expression.value.operator
              values   = verdict_expression.value.values

              evaluate {
                attribute = verdict_expression.value.property
              }
            }
          }

          dynamic "dmarc_expression" {
            for_each = unless.value.kind == "dmarc" ? [unless.value] : []

            content {
              operator = dmarc_expression.value.operator
              values   = dmarc_expression.value.values
            }
          }

          dynamic "ip_expression" {
            for_each = unless.value.kind == "ip" ? [unless.value] : []

            content {
              operator = ip_expression.value.operator
              values   = ip_expression.value.values

              evaluate {
                attribute = ip_expression.value.property
              }
            }
          }

          dynamic "number_expression" {
            for_each = unless.value.kind == "number" ? [unless.value] : []

            content {
              operator = number_expression.value.operator
              value    = tonumber(number_expression.value.values[0])

              evaluate {
                attribute = number_expression.value.property
              }
            }
          }

          dynamic "boolean_expression" {
            for_each = contains(["boolean", "list"], unless.value.kind) ? [unless.value] : []

            content {
              operator = contains(["true", "IN_ADDRESS_LIST"], boolean_expression.value.kind == "list" ? boolean_expression.value.operator : boolean_expression.value.values[0]) ? "IS_TRUE" : "IS_FALSE"

              evaluate {
                attribute = boolean_expression.value.kind == "list" ? null : boolean_expression.value.property

                dynamic "is_in_address_list" {
                  for_each = boolean_expression.value.kind == "list" ? [boolean_expression.value] : []

                  content {
                    address_lists = is_in_address_list.value.values
                    attribute     = is_in_address_list.value.property
                  }
                }
              }
            }
          }
        }
      }

      dynamic "action" {
        for_each = rule.value.actions

        content {
          dynamic "add_header" {
            for_each = action.value.add_header == null ? [] : [action.value.add_header]

            content {
              header_name  = add_header.value.name
              header_value = add_header.value.value
            }
          }

          dynamic "archive" {
            for_each = action.value.archive == null ? [] : [action.value.archive]

            content {
              target_archive        = archive.value.id == null ? aws_mailmanager_archive.this[0].id : archive.value.id
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "write_to_s3" {
            for_each = action.value.s3 == null ? [] : [action.value.s3]

            content {
              role_arn              = local.role_arn
              s3_bucket             = split(":::", write_to_s3.value.bucket_arn)[1]
              s3_prefix             = write_to_s3.value.prefix
              s3_sse_kms_key_id     = write_to_s3.value.encrypted_bucket == null ? null : write_to_s3.value.encrypted_bucket.kms_key_arn
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "publish_to_sns" {
            for_each = action.value.sns == null ? [] : [action.value.sns]

            content {
              role_arn              = local.role_arn
              topic_arn             = publish_to_sns.value.topic_arn
              payload_type          = publish_to_sns.value.headers_only ? "HEADERS" : "CONTENT"
              encoding              = publish_to_sns.value.base64 ? "BASE64" : "UTF-8"
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "invoke_lambda" {
            for_each = action.value.lambda == null ? [] : [action.value.lambda]

            content {
              role_arn              = local.role_arn
              function_arn          = invoke_lambda.value.function_arn
              invocation_type       = invoke_lambda.value.wait ? "REQUEST_RESPONSE" : "EVENT"
              retry_time_minutes    = invoke_lambda.value.retry_minutes
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "relay" {
            for_each = action.value.relay == null ? [] : [action.value.relay]

            content {
              relay                 = aws_mailmanager_relay.this[relay.value.to].id
              mail_from             = relay.value.keep_mail_from ? "PRESERVE" : "REPLACE"
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "replace_recipient" {
            for_each = action.value.replace_recipients == null ? [] : [action.value.replace_recipients]

            content {
              replace_with = replace_recipient.value
            }
          }

          dynamic "send" {
            for_each = action.value.send == null ? [] : [action.value.send]

            content {
              role_arn              = local.role_arn
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "bounce" {
            for_each = action.value.bounce == null ? [] : [action.value.bounce]

            content {
              role_arn              = local.role_arn
              sender                = bounce.value.sender
              diagnostic_message    = bounce.value.reason
              message               = bounce.value.message
              smtp_reply_code       = bounce.value.smtp_code
              status_code           = bounce.value.status_code
              action_failure_policy = upper(action.value.on_failure)
            }
          }

          dynamic "drop" {
            for_each = action.value.drop ? [1] : []

            content {}
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.wrong_conditions) == 0
      error_message = "rules[*].conditions and unless have a property, operator or value that does not fit, see the table in the README: ${join("; ", local.wrong_conditions)}."
    }

    precondition {
      condition     = alltrue([for arn in concat(local.sns_actions[*].topic_arn, local.lambda_actions[*].function_arn) : split(":", arn)[3] == local.region && split(":", arn)[4] == local.account_id])
      error_message = "The topics and functions in rules must be in this account and in ${local.region}. AWS allows no others here. Only an S3 bucket can be elsewhere."
    }

    precondition {
      condition     = length([for action in local.actions : action if action.relay != null || action.send != null]) <= 10
      error_message = "rules can have at most 10 actions of the kinds relay and send together."
    }
  }
}

module "role" {
  source = "../../../security/iam/role"
  count  = local.own_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ses-receiving-rules-${terraform_data.region.output}"
  description              = "Lets SES run the rules of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["ses.amazonaws.com"]
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
  inline_policies          = { run-rules = { statements = local.role_statements } }

  trust_conditions = {
    "ses.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:ses:${local.region}:${local.account_id}:mailmanager-rule-set/*"]
    }
  }
}
