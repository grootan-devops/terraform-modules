resource "aws_bedrockagentcore_policy_engine" "this" {
  for_each = length(var.policies) > 0 ? { this = true } : {}

  name               = local.policy_engine_name
  description        = "Policies of the gateway ${local.gateway_name}"
  encryption_key_arn = var.kms_key_arn
  tags               = local.tags

  depends_on = [data.aws_kms_key.this]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_bedrockagentcore_policy" "permit" {
  for_each = { for label, kind in local.policy_kinds : label => kind if kind == "permit" }

  name             = local.policy_names[each.key]
  policy_engine_id = aws_bedrockagentcore_policy_engine.this["this"].policy_engine_id
  validation_mode  = local.policy_validation_mode

  definition {
    cedar {
      statement = trimspace(replace(var.policies[each.key], "{gateway_arn}", aws_bedrockagentcore_gateway.this.gateway_arn))
    }
  }

  timeouts {
    create = "15m"
    update = "15m"
    delete = "15m"
  }

  depends_on = [aws_bedrockagentcore_gateway_target.this]
}

resource "aws_bedrockagentcore_policy" "forbid" {
  for_each = { for label, kind in local.policy_kinds : label => kind if kind == "forbid" }

  name             = local.policy_names[each.key]
  policy_engine_id = aws_bedrockagentcore_policy_engine.this["this"].policy_engine_id
  validation_mode  = local.policy_validation_mode

  definition {
    cedar {
      statement = trimspace(replace(var.policies[each.key], "{gateway_arn}", aws_bedrockagentcore_gateway.this.gateway_arn))
    }
  }

  timeouts {
    create = "15m"
    update = "15m"
    delete = "15m"
  }

  depends_on = [aws_bedrockagentcore_gateway_target.this, aws_bedrockagentcore_policy.permit]
}
