resource "aws_api_gateway_usage_plan" "this" {
  for_each = var.usage_plans

  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  api_stages {
    api_id = aws_api_gateway_rest_api.this.id
    stage  = aws_api_gateway_stage.this.stage_name
  }

  dynamic "throttle_settings" {
    for_each = each.value.rate == null ? [] : [each.value]

    content {
      rate_limit  = throttle_settings.value.rate
      burst_limit = throttle_settings.value.burst
    }
  }

  dynamic "quota_settings" {
    for_each = each.value.quota == null ? [] : [each.value.quota]

    content {
      limit  = quota_settings.value.limit
      period = quota_settings.value.period
      offset = quota_settings.value.offset
    }
  }
}

resource "aws_cloudcontrolapi_resource" "usage_plan_key" {
  for_each = local.usage_plan_keys

  type_name = "AWS::ApiGateway::UsagePlanKey"

  desired_state = jsonencode({
    KeyId       = each.value.id
    KeyType     = "API_KEY"
    UsagePlanId = aws_api_gateway_usage_plan.this[each.value.plan].id
  })
}
