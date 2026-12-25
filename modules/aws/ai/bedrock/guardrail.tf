resource "aws_bedrock_guardrail" "this" {
  count = var.guardrail == null ? 0 : 1

  name                      = local.guardrail_name
  description               = coalesce(var.guardrail.description, "Guardrail ${local.guardrail_name}")
  blocked_input_messaging   = var.guardrail.blocked_input_message
  blocked_outputs_messaging = var.guardrail.blocked_output_message
  kms_key_arn               = var.kms_key_arn
  tags                      = merge(local.tags, { Name = local.guardrail_name })

  dynamic "cross_region_config" {
    for_each = local.standard ? [local.profile] : []

    content {
      guardrail_profile_identifier = "arn:${data.aws_partition.current.partition}:bedrock:${local.region}:${data.aws_caller_identity.current.account_id}:guardrail-profile/${cross_region_config.value}"
    }
  }

  dynamic "content_policy_config" {
    for_each = length(local.active_filters) > 0 ? [local.active_filters] : []

    content {
      tier_config = [{ tier_name = var.guardrail.tier }]

      dynamic "filters_config" {
        for_each = content_policy_config.value

        content {
          type              = filters_config.key
          input_action      = local.actions[filters_config.value.input]
          input_enabled     = filters_config.value.input != "off"
          input_modalities  = filters_config.value.content
          input_strength    = filters_config.value.input == "off" ? "NONE" : filters_config.value.strength
          output_action     = local.actions[filters_config.value.output]
          output_enabled    = filters_config.value.output != "off"
          output_modalities = filters_config.key == "PROMPT_ATTACK" ? ["TEXT"] : filters_config.value.content
          output_strength   = filters_config.value.output == "off" ? "NONE" : filters_config.value.output_strength
        }
      }
    }
  }

  dynamic "topic_policy_config" {
    for_each = length(local.denied_topics) > 0 ? [local.denied_topics] : []

    content {
      tier_config = [{ tier_name = var.guardrail.tier }]

      dynamic "topics_config" {
        for_each = topic_policy_config.value

        content {
          name       = topics_config.key
          type       = "DENY"
          definition = topics_config.value.definition
          examples   = topics_config.value.examples
        }
      }
    }
  }

  dynamic "word_policy_config" {
    for_each = length(local.blocked_words) > 0 || var.guardrail.profanity != null ? [local.blocked_words] : []

    content {
      dynamic "words_config" {
        for_each = word_policy_config.value

        content {
          text           = words_config.value
          input_action   = local.actions[var.guardrail.blocked_words.input]
          input_enabled  = var.guardrail.blocked_words.input != "off"
          output_action  = local.actions[var.guardrail.blocked_words.output]
          output_enabled = var.guardrail.blocked_words.output != "off"
        }
      }

      dynamic "managed_word_lists_config" {
        for_each = var.guardrail.profanity[*]

        content {
          type           = "PROFANITY"
          input_action   = local.actions[managed_word_lists_config.value.input]
          input_enabled  = managed_word_lists_config.value.input != "off"
          output_action  = local.actions[managed_word_lists_config.value.output]
          output_enabled = managed_word_lists_config.value.output != "off"
        }
      }
    }
  }

  dynamic "sensitive_information_policy_config" {
    for_each = length(local.personal_data) + length(local.patterns) > 0 ? [1] : []

    content {
      dynamic "pii_entities_config" {
        for_each = local.personal_data

        content {
          type           = pii_entities_config.key
          action         = local.actions[pii_entities_config.value.strongest]
          input_action   = local.actions[pii_entities_config.value.input]
          input_enabled  = pii_entities_config.value.input != "off"
          output_action  = local.actions[pii_entities_config.value.output]
          output_enabled = pii_entities_config.value.output != "off"
        }
      }

      dynamic "regexes_config" {
        for_each = local.patterns

        content {
          name           = regexes_config.key
          pattern        = regexes_config.value.regex
          description    = regexes_config.value.description
          action         = local.actions[regexes_config.value.strongest]
          input_action   = local.actions[regexes_config.value.input]
          input_enabled  = regexes_config.value.input != "off"
          output_action  = local.actions[regexes_config.value.output]
          output_enabled = regexes_config.value.output != "off"
        }
      }
    }
  }

  dynamic "contextual_grounding_policy_config" {
    for_each = length(local.grounding) > 0 ? [local.grounding] : []

    content {
      dynamic "filters_config" {
        for_each = contextual_grounding_policy_config.value

        content {
          type      = filters_config.key
          threshold = filters_config.value
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !local.standard || length(local.profile_regions) > 0
      error_message = "tier = STANDARD needs a guardrail profile that works in ${local.region}. The module knows none${local.profile == "" ? "" : " for ${local.profile}"}. Use tier = CLASSIC, or set guardrail.cross_region with profile and regions."
    }
  }
}

resource "aws_bedrock_guardrail_version" "this" {
  count = try(var.guardrail.publish_version, false) ? 1 : 0

  guardrail_arn = local.guardrail_arn
  description   = "${var.guardrail.version_description} (rules ${local.rules_code})"
  skip_destroy  = true

  lifecycle {
    create_before_destroy = true
  }
}
