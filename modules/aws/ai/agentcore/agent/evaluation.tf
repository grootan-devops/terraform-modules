locals {
  scored_log_groups = local.online == null ? [] : local.online.log_group_names == null ? ["/aws/bedrock-agentcore/runtimes/${local.runtime_id}-${local.online.endpoint}"] : local.online.log_group_names

  evaluation_model_arns  = distinct(flatten([for user, arns in local.model_arns : arns if startswith(user, "evaluator_")]))
  evaluation_lambda_arns = [for evaluator in values(local.evaluators) : evaluator.lambda.arn if evaluator.lambda != null]
}

resource "aws_bedrockagentcore_evaluator" "this" {
  for_each = local.evaluators

  evaluator_name = "${local.agent_name}_${each.key}"
  description    = each.value.description
  level          = upper(each.value.level)
  kms_key_arn    = var.encryption == "customer_key" ? var.kms_key_arn : null
  tags           = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "_", "-")}" })

  evaluator_config {
    dynamic "llm_as_a_judge" {
      for_each = each.value.model == null ? [] : [each.value]

      content {
        instructions = llm_as_a_judge.value.instructions

        model_config {
          bedrock_evaluator_model_config {
            model_id = llm_as_a_judge.value.model.id

            dynamic "inference_config" {
              for_each = llm_as_a_judge.value.model.max_tokens == null && llm_as_a_judge.value.model.temperature == null && llm_as_a_judge.value.model.top_p == null ? [] : [llm_as_a_judge.value.model]

              content {
                max_tokens  = inference_config.value.max_tokens
                temperature = inference_config.value.temperature
                top_p       = inference_config.value.top_p
              }
            }
          }
        }

        rating_scale {
          dynamic "numerical" {
            for_each = { for label, rating in llm_as_a_judge.value.ratings : label => rating if rating.value != null }

            content {
              label      = numerical.key
              definition = numerical.value.definition
              value      = numerical.value.value
            }
          }

          dynamic "categorical" {
            for_each = { for label, rating in llm_as_a_judge.value.ratings : label => rating if rating.value == null }

            content {
              label      = categorical.key
              definition = categorical.value.definition
            }
          }
        }
      }
    }

    dynamic "code_based" {
      for_each = each.value.lambda == null ? [] : [each.value.lambda]

      content {
        lambda_config {
          lambda_arn                = code_based.value.arn
          lambda_timeout_in_seconds = code_based.value.timeout_seconds
        }
      }
    }
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_bedrockagentcore_online_evaluation_config" "this" {
  count = local.online == null ? 0 : 1

  online_evaluation_config_name = local.agent_name
  description                   = "Scores conversations of the agent ${local.rendered_name}"
  evaluation_execution_role_arn = var.evaluation.role == null ? module.evaluation_role[0].arn : var.evaluation.role.arn
  enable_on_create              = local.online.enabled
  execution_status              = local.online.enabled ? "ENABLED" : "DISABLED"
  tags                          = local.tags

  data_source_config {
    cloudwatch_logs {
      log_group_names = local.scored_log_groups
      service_names   = [coalesce(local.online.service_name, "${local.runtime_name}.${local.online.endpoint}")]
    }
  }

  dynamic "evaluator" {
    for_each = setunion(local.online.builtin, [for label in keys(local.evaluators) : aws_bedrockagentcore_evaluator.this[label].evaluator_id])

    content {
      evaluator_id = evaluator.value
    }
  }

  rule {
    sampling_config {
      sampling_percentage = local.online.sampling_percent
    }

    session_config {
      session_timeout_minutes = local.online.session_timeout_minutes
    }

    dynamic "filter" {
      for_each = local.online.filters

      content {
        key      = filter.value.key
        operator = filter.value.operator

        value {
          string_value  = filter.value.text
          double_value  = filter.value.number
          boolean_value = filter.value.flag
        }
      }
    }
  }

  depends_on = [module.evaluation_role, aws_cloudcontrolapi_resource.endpoint, aws_bedrockagentcore_agent_runtime_endpoint.this]
}

module "evaluation_role" {
  source = "../../../security/iam/role"
  count  = local.online == null ? 0 : var.evaluation.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-agent-evaluation-${terraform_data.region.output}"
  description              = "Lets AgentCore score conversations of the agent ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["bedrock-agentcore.amazonaws.com"]
  managed_policy_arns      = var.evaluation.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  trust_conditions = {
    "bedrock-agentcore.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["${local.agentcore_arn}:evaluator/*", "${local.agentcore_arn}:online-evaluation-config/*"]
    }
  }

  inline_policies = {
    score-conversations = { json = jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid      = "FindConversations"
            Effect   = "Allow"
            Action   = ["logs:DescribeLogGroups", "logs:GetQueryResults"]
            Resource = ["*"]
          },
          {
            Sid      = "ReadConversations"
            Effect   = "Allow"
            Action   = ["logs:DescribeIndexPolicies", "logs:PutIndexPolicy", "logs:StartQuery"]
            Resource = flatten([for name in local.scored_log_groups : ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${name}", "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${name}:*"]])
          },
          {
            Sid      = "WriteScores"
            Effect   = "Allow"
            Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
            Resource = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/bedrock-agentcore/evaluations/*"]
          },
        ],
        [for arns in [local.evaluation_model_arns] : {
          Sid      = "CallModel"
          Effect   = "Allow"
          Action   = local.model_actions
          Resource = arns
        } if length(arns) > 0],
        [for arns in [local.evaluation_lambda_arns] : {
          Sid      = "CallFunctions"
          Effect   = "Allow"
          Action   = ["lambda:GetFunction", "lambda:InvokeFunction"]
          Resource = arns
        } if length(arns) > 0],
      )
    }) }
  }
}
