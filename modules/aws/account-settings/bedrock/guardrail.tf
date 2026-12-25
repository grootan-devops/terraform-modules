resource "aws_bedrock_enforced_guardrail_configuration" "this" {
  count = var.enforced_guardrail == null ? 0 : 1

  guardrail_arn     = var.enforced_guardrail.arn
  guardrail_version = var.enforced_guardrail.version

  selective_content_guarding {
    system   = var.enforced_guardrail.system_prompts
    messages = var.enforced_guardrail.messages
  }

  dynamic "model_enforcement" {
    for_each = local.guardrail_scope

    content {
      included_models = model_enforcement.value.included
      excluded_models = model_enforcement.value.excluded
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", var.enforced_guardrail.arn)[3] == local.region
      error_message = "enforced_guardrail.arn must name a guardrail in Region ${local.region}. Got \"${var.enforced_guardrail.arn}\"."
    }
  }
}
