resource "aws_bedrock_guardrail" "this" {
  name                      = local.rendered_name
  description               = var.guardrail.description
  blocked_input_messaging   = var.guardrail.blocked_input_message
  blocked_outputs_messaging = var.guardrail.blocked_output_message
  kms_key_arn               = data.aws_kms_key.this.arn

  dynamic "content_policy_config" {
    for_each = length(var.guardrail.content_filters) > 0 ? [1] : []

    content {
      dynamic "filters_config" {
        for_each = var.guardrail.content_filters

        content {
          type            = filters_config.key
          input_strength  = filters_config.value.input_strength
          output_strength = filters_config.value.output_strength
        }
      }
    }
  }

  dynamic "sensitive_information_policy_config" {
    for_each = length(var.guardrail.pii_entities) > 0 ? [1] : []

    content {
      dynamic "pii_entities_config" {
        for_each = var.guardrail.pii_entities

        content {
          type   = pii_entities_config.key
          action = pii_entities_config.value
        }
      }
    }
  }

  dynamic "topic_policy_config" {
    for_each = length(var.guardrail.denied_topics) > 0 ? [1] : []

    content {
      dynamic "topics_config" {
        for_each = var.guardrail.denied_topics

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
    for_each = length(var.guardrail.blocked_words) > 0 || var.guardrail.profanity_filter ? [1] : []

    content {
      dynamic "words_config" {
        for_each = toset(var.guardrail.blocked_words)

        content {
          text = words_config.value
        }
      }

      dynamic "managed_word_lists_config" {
        for_each = var.guardrail.profanity_filter ? [1] : []

        content {
          type = "PROFANITY"
        }
      }
    }
  }

  tags = local.tags
}

resource "aws_bedrock_guardrail_version" "this" {
  for_each = var.guardrail.create_version ? { this = true } : {}

  guardrail_arn = aws_bedrock_guardrail.this.guardrail_arn
  description   = var.guardrail.version_description
}
