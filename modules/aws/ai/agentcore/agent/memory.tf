locals {
  memory_name    = local.makes_memory ? coalesce(var.memory.name, local.agent_name) : null
  memory_key     = var.encryption == "customer_key" ? var.kms_key_arn : null
  strategies     = local.makes_memory ? var.memory.strategies : {}
  memory_prompts = local.makes_memory ? var.memory.model != null : false
  memory_role    = !local.memory_prompts ? null : var.memory.role == null ? module.memory_role[0].arn : var.memory.role.arn

  own_strategies = merge([for label, strategy in local.strategies : {
    for name, namespace in merge(
      { (label) = local.namespaces[label].records },
      strategy.type != "episodic" || local.namespaces[label].records == local.namespaces[label].reflections ? {} : { "${label}-lessons" = local.namespaces[label].reflections },
      ) : name => {
      strategy_id     = aws_bedrockagentcore_memory_strategy.this[label].memory_strategy_id
      namespace       = replace(namespace, "{memoryStrategyId}", aws_bedrockagentcore_memory_strategy.this[label].memory_strategy_id)
      search          = strategy.search
      top_k           = strategy.top_k
      relevance_score = strategy.relevance_score
    }
  }]...)

  known_strategies  = var.memory == null ? {} : local.makes_memory ? local.own_strategies : var.memory.existing.strategies
  memory_strategies = { for label, strategy in local.known_strategies : label => { strategy_id = strategy.strategy_id, namespace = strategy.namespace } }

  memory_searches = {
    for namespace, found in { for strategy in values(local.known_strategies) : strategy.namespace => strategy... if strategy.search } : namespace => {
      for key, value in {
        StrategyId     = length(distinct(found[*].strategy_id)) == 1 ? found[0].strategy_id : null
        TopK           = max([for strategy in found : coalesce(strategy.top_k, 10)]...)
        RelevanceScore = min([for strategy in found : strategy.relevance_score == null ? 0.25 : strategy.relevance_score]...)
      } : key => value if value != null
    }
  }

  strategy_types = {
    semantic        = { aws = "SEMANTIC", own = "SEMANTIC_OVERRIDE" }
    summary         = { aws = "SUMMARIZATION", own = "SUMMARY_OVERRIDE" }
    user_preference = { aws = "USER_PREFERENCE", own = "USER_PREFERENCE_OVERRIDE" }
    episodic        = { aws = "EPISODIC", own = "EPISODIC_OVERRIDE" }
  }

  actor_namespace   = "/strategies/{memoryStrategyId}/actors/{actorId}/"
  session_namespace = "/strategies/{memoryStrategyId}/actors/{actorId}/sessions/{sessionId}/"

  namespaces = { for label, strategy in local.strategies : label => {
    records     = coalesce(strategy.namespace, contains(["summary", "episodic"], strategy.type) ? local.session_namespace : local.actor_namespace)
    reflections = coalesce(strategy.reflection_namespace, local.actor_namespace)
  } }
}

resource "aws_bedrockagentcore_memory" "this" {
  count = local.makes_memory ? 1 : 0

  name                      = local.memory_name
  description               = "Memory of the agent ${local.rendered_name}"
  event_expiry_duration     = var.memory.retention_days
  encryption_key_arn        = local.memory_key
  memory_execution_role_arn = local.memory_role
  tags                      = local.tags

  lifecycle {
    ignore_changes = [name, encryption_key_arn]

    postcondition {
      condition     = self.name == local.memory_name
      error_message = "The memory is ${self.name} in AWS, but the inputs give ${local.memory_name}. A new name deletes the memory with everything in it. Set memory.name = \"${self.name}\" to keep it, or plan with -replace for the memory if you do not need it."
    }

    postcondition {
      condition     = self.encryption_key_arn == local.memory_key
      error_message = "The memory uses ${self.encryption_key_arn == null ? "a key of AWS" : "the key ${self.encryption_key_arn}"}. AWS cannot change the key of a memory: a change would delete it with everything in it. Go back to the old key, or plan with -replace for the memory if you do not need it."
    }
  }

  depends_on = [module.memory_role, data.aws_kms_key.this]
}

resource "aws_bedrockagentcore_memory_strategy" "this" {
  for_each = local.strategies

  memory_id           = aws_bedrockagentcore_memory.this[0].id
  name                = each.key
  type                = each.value.prompts == null ? local.strategy_types[each.value.type].aws : "CUSTOM"
  namespace_templates = [local.namespaces[each.key].records]

  dynamic "reflection_configuration" {
    for_each = each.value.type == "episodic" && each.value.prompts == null ? [local.namespaces[each.key].reflections] : []

    content {
      namespace_templates = [reflection_configuration.value]
    }
  }

  dynamic "configuration" {
    for_each = each.value.prompts == null ? [] : [each.value.prompts]

    content {
      type = local.strategy_types[each.value.type].own

      dynamic "extraction" {
        for_each = configuration.value.extraction == null ? [] : [configuration.value.extraction]

        content {
          append_to_prompt = extraction.value
          model_id         = var.memory.model.id
        }
      }

      consolidation {
        append_to_prompt = configuration.value.consolidation
        model_id         = var.memory.model.id
      }

      dynamic "reflection" {
        for_each = configuration.value.reflection == null ? [] : [configuration.value.reflection]

        content {
          append_to_prompt    = reflection.value
          model_id            = var.memory.model.id
          namespace_templates = [local.namespaces[each.key].reflections]
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [type, configuration[0].type]

    postcondition {
      condition     = self.type == (each.value.prompts == null ? local.strategy_types[each.value.type].aws : "CUSTOM") && (each.value.prompts == null ? true : try(self.configuration[0].type == local.strategy_types[each.value.type].own, false))
      error_message = "memory.strategies.${each.key} has another type in AWS (${self.type}). A change deletes what this strategy has learned. Use a new label for the new type, and remove ${each.key} when you do not need it any more."
    }
  }
}

module "memory_role" {
  source = "../../../security/iam/role"
  count  = !local.memory_prompts ? 0 : var.memory.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-agent-memory-${terraform_data.region.output}"
  description              = "Lets the memory of the agent ${local.rendered_name} call its model."
  tags                     = var.tags
  trusted_services         = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions         = local.agentcore_trust
  managed_policy_arns      = var.memory.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    call-model = { statements = { CallModel = { actions = local.model_actions, resources = local.model_arns["memory"] } } }
  }
}
