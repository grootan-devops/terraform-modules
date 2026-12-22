resource "aws_bedrockagentcore_gateway" "this" {
  for_each = var.gateway.create ? toset(["this"]) : toset([])

  name            = local.id
  description     = var.gateway.description
  role_arn        = aws_iam_role.gateway[each.key].arn
  kms_key_arn     = data.aws_kms_key.this.arn
  protocol_type   = "MCP"
  authorizer_type = "AWS_IAM"

  tags = local.tags

  depends_on = [aws_iam_role_policy.gateway]
}

resource "aws_bedrockagentcore_gateway_target" "lambda" {
  for_each = var.gateway.lambda_targets

  gateway_identifier = local.gateway.gateway_id
  name               = each.key
  description        = each.value.description

  credential_provider_configuration {
    gateway_iam_role {}
  }

  target_configuration {
    mcp {
      lambda {
        lambda_arn = each.value.lambda_arn

        tool_schema {
          dynamic "inline_payload" {
            for_each = each.value.tools

            content {
              name        = inline_payload.key
              description = inline_payload.value.description

              input_schema {
                type = "object"

                dynamic "property" {
                  for_each = inline_payload.value.properties

                  content {
                    name        = property.key
                    type        = property.value.type
                    description = property.value.description
                    required    = property.value.required
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  # A new target must not be created before the role may invoke it.
  depends_on = [aws_iam_role_policy.gateway]
}

# The connector works with knowledge bases of type MANAGED only; others go through a Lambda target.
resource "aws_bedrockagentcore_gateway_target" "knowledge_base" {
  for_each = var.gateway.knowledge_bases

  gateway_identifier = local.gateway.gateway_id
  name               = each.key
  description        = each.value.description

  credential_provider_configuration {
    gateway_iam_role {}
  }

  target_configuration {
    mcp {
      connector {
        enabled = sort(tolist(each.value.tools))

        source {
          connector_id = "bedrock-knowledge-bases"
        }

        dynamic "configuration" {
          for_each = sort(tolist(each.value.tools))

          content {
            name        = configuration.value
            description = each.value.description
            parameter_values = configuration.value == "Retrieve" ? jsonencode({
              knowledgeBaseId = split("/", each.value.arn)[1]
              }) : jsonencode({
              retrievers = [
                {
                  description   = each.value.description
                  configuration = { knowledgeBase = { knowledgeBaseId = split("/", each.value.arn)[1] } }
                },
              ]
              agenticRetrieveConfiguration = { foundationModelType = "MANAGED", rerankingModelType = "MANAGED" }
            })
          }
        }
      }
    }
  }

  depends_on = [aws_iam_role_policy.gateway]
}
