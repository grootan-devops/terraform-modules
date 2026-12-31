resource "aws_bedrockagentcore_gateway_rule" "this" {
  for_each = var.rules

  gateway_identifier = aws_bedrockagentcore_gateway.this.gateway_id
  priority           = each.value.priority
  description        = coalesce(each.value.description, each.key)

  dynamic "condition" {
    for_each = length(each.value.paths) > 0 ? [each.value.paths] : []

    content {
      match_paths {
        any_of = [for label in condition.value : "/${label}/*"]
      }
    }
  }

  dynamic "condition" {
    for_each = length(each.value.principals) > 0 ? [each.value.principals] : []

    content {
      match_principals {
        dynamic "any_of" {
          for_each = condition.value

          content {
            iam_principal {
              arn      = any_of.value
              operator = can(regex("[*?]", any_of.value)) ? "StringLike" : "StringEquals"
            }
          }
        }
      }
    }
  }

  action {
    route_to_target {
      dynamic "static_route" {
        for_each = each.value.target == null ? [] : [each.value.target]

        content {
          target_name = static_route.value
        }
      }

      dynamic "weighted_route" {
        for_each = length(each.value.split) > 0 ? [each.value.split] : []

        content {
          dynamic "traffic_split" {
            for_each = weighted_route.value

            content {
              name        = traffic_split.key
              target_name = traffic_split.key
              weight      = traffic_split.value
            }
          }
        }
      }
    }
  }

  depends_on = [aws_bedrockagentcore_gateway_target.this]
}

resource "aws_cloudcontrolapi_resource" "rate_limit" {
  for_each = var.rate_limits

  type_name = "AWS::BedrockAgentCore::GatewayRateLimit"

  desired_state = jsonencode({
    GatewayIdentifier = aws_bedrockagentcore_gateway.this.gateway_id
    RateLimitId       = each.key
    Description       = coalesce(each.value.description, each.key)
    DimensionKeys     = [for key in each.value.by : lookup(local.rate_limit_keys, key, key)]
    Entries = [for entry in each.value.limits : merge(
      { Dimensions = { for key in each.value.by : lookup(local.rate_limit_keys, key, key) => lookup(entry.match, key, "*") } },
      { for name, rate in { Requests = entry.requests_per_second } : name => [{ Rate = rate, Period = "second" }] if rate != null },
      { for name, rate in { Requests = entry.requests_per_minute } : name => [{ Rate = rate, Period = "minute" }] if rate != null },
      { for name, rate in { Connections = entry.connections } : name => [{ Rate = rate, Period = "second" }] if rate != null },
    )]
  })

  depends_on = [aws_bedrockagentcore_gateway_target.this]

  lifecycle {
    replace_triggered_by = [aws_bedrockagentcore_gateway.this.gateway_id]
  }
}
