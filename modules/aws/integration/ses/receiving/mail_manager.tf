resource "aws_mailmanager_traffic_policy" "this" {
  name                   = local.rendered_name
  default_action         = "DENY"
  max_message_size_bytes = var.max_message_size_mb == null ? null : var.max_message_size_mb * 1048576
  tags                   = local.tags

  dynamic "policy_statement" {
    for_each = local.policy_statements

    content {
      action = policy_statement.value.action

      dynamic "condition" {
        for_each = policy_statement.value.checks

        content {
          dynamic "string_expression" {
            for_each = condition.value.kind == "string" ? [condition.value] : []

            content {
              operator = string_expression.value.operator
              values   = string_expression.value.values

              evaluate {
                attribute = "RECIPIENT"
              }
            }
          }

          dynamic "boolean_expression" {
            for_each = condition.value.kind == "list" ? [condition.value] : []

            content {
              operator = boolean_expression.value.operator

              evaluate {
                is_in_address_list {
                  address_lists = boolean_expression.value.values
                  attribute     = "RECIPIENT"
                }
              }
            }
          }

          dynamic "ip_expression" {
            for_each = condition.value.kind == "ipv4" ? [condition.value] : []

            content {
              operator = ip_expression.value.operator
              values   = ip_expression.value.values

              evaluate {
                attribute = "SENDER_IP"
              }
            }
          }

          dynamic "ipv6_expression" {
            for_each = condition.value.kind == "ipv6" ? [condition.value] : []

            content {
              operator = ipv6_expression.value.operator
              values   = ipv6_expression.value.values

              evaluate {
                attribute = "SENDER_IPV6"
              }
            }
          }

          dynamic "tls_expression" {
            for_each = condition.value.kind == "tls" ? [condition.value] : []

            content {
              operator = tls_expression.value.operator
              value    = tls_expression.value.values[0]

              evaluate {
                attribute = "TLS_PROTOCOL"
              }
            }
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.policy_statements) <= 20
      error_message = "The traffic policy would have ${length(local.policy_statements)} statements, and AWS allows 20. Each address list needs one, and allowed_sources with IPv4 and IPv6 doubles those for allowed recipients. Put the addresses into fewer lists."
    }
  }
}

resource "aws_mailmanager_ingress_point" "this" {
  name              = local.rendered_name
  type              = local.types[var.connection.type]
  rule_set_id       = aws_mailmanager_rule_set.this.id
  traffic_policy_id = aws_mailmanager_traffic_policy.this.id
  tls_policy        = local.fips ? "FIPS" : var.tls == "optional" ? "OPTIONAL" : "REQUIRED"
  status_to_update  = var.enabled ? "ACTIVE" : "CLOSED"
  tags              = local.tags

  dynamic "ingress_point_configuration" {
    for_each = var.connection.type == "open" ? [] : [var.connection]

    content {
      secret_arn = ingress_point_configuration.value.password_secret_arn

      dynamic "tls_auth_configuration" {
        for_each = ingress_point_configuration.value.type == "certificate" ? [ingress_point_configuration.value] : []

        content {
          trust_store {
            ca_content  = tls_auth_configuration.value.ca_certificates
            crl_content = tls_auth_configuration.value.revocation_lists
            kms_key_arn = local.kms_key_arn
          }
        }
      }
    }
  }

  network_configuration {
    dynamic "public_network_configuration" {
      for_each = local.public ? [upper(var.connection.ip_type)] : []

      content {
        ip_type = public_network_configuration.value
      }
    }

    dynamic "private_network_configuration" {
      for_each = local.public ? [] : [var.connection.vpc_endpoint]

      content {
        vpc_endpoint_id = private_network_configuration.value.id
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !var.fips || local.fips_region
      error_message = "fips = true works only in Regions of the US and Canada. This is ${local.region}."
    }

    precondition {
      condition     = var.connection.password_secret_arn == null ? true : split(":", var.connection.password_secret_arn)[3] == local.region
      error_message = "connection.password_secret_arn must be a secret in ${local.region}, the Region of this module."
    }
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_mailmanager_archive" "this" {
  count = var.archive == null ? 0 : 1

  name        = local.archive_name
  kms_key_arn = local.kms_key_arn
  tags        = local.tags

  retention {
    retention_period = var.archive.retention
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_mailmanager_relay" "this" {
  for_each = var.relays

  name        = "${local.rendered_name}-${each.key}"
  server_name = each.value.server
  server_port = each.value.port
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  authentication {
    secret_arn = each.value.login == null ? null : each.value.login.secret_arn

    dynamic "no_authentication" {
      for_each = each.value.login == null ? [1] : []

      content {}
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}
