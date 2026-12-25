resource "aws_bedrock_guardrail_resource_policy" "guardrail" {
  count = var.shared_with != null && var.guardrail != null ? 1 : 0

  resource_arn = local.guardrail_arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = ["bedrock:ApplyGuardrail"]
      Resource  = local.guardrail_arn
      Condition = local.shared_condition
    }]
  })

  lifecycle {
    precondition {
      condition     = length(jsonencode(local.shared_paths)) <= 20000
      error_message = "shared_with has too many units for one policy: AWS allows 20480 characters. Got ${length(local.shared_paths)} units."
    }
  }
}

resource "aws_bedrock_guardrail_resource_policy" "profile" {
  for_each = local.shared_profiles

  resource_arn = local.profile_arns[each.key]
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = ["bedrock:ApplyGuardrail"]
      Resource  = local.profile_arns[each.key]
      Condition = local.shared_condition
    }]
  })
}
