resource "aws_ssm_parameter" "this" {
  for_each = { for key, parameter in var.parameters : key => parameter if !contains(local.cloud_control_keys, key) }

  name            = local.names[each.key]
  description     = each.value.description
  type            = local.parameters[each.key].type
  insecure_value  = local.parameters[each.key].value
  tier            = each.value.tier
  data_type       = each.value.data_type
  allowed_pattern = each.value.allowed_pattern
  tags            = merge(local.tags, { Name = local.names[each.key] })
}

resource "aws_cloudcontrolapi_resource" "this" {
  for_each = { for key, parameter in var.parameters : key => parameter if contains(local.cloud_control_keys, key) }

  type_name = "AWS::SSM::Parameter"

  desired_state = jsonencode(merge(
    {
      Name     = local.names[each.key]
      Type     = local.parameters[each.key].type
      Value    = local.parameters[each.key].value
      Tier     = each.value.tier
      DataType = each.value.data_type
      Tags     = merge(local.tags, { Name = local.names[each.key] })
    },
    each.value.description == null ? {} : { Description = each.value.description },
    each.value.allowed_pattern == null ? {} : { AllowedPattern = each.value.allowed_pattern },
    length(local.parameters[each.key].policies) == 0 ? {} : { Policies = jsonencode(local.parameters[each.key].policies) },
  ))

  lifecycle {
    precondition {
      condition     = try(timecmp(each.value.policies.expires_at, plantimestamp()) > 0, true)
      error_message = "parameters[\"${each.key}\"].policies.expires_at is in the past, and AWS has deleted the parameter. Remove the entry, or set a later time."
    }
  }
}

resource "aws_ssm_parameter" "secret" {
  for_each = var.secrets

  name             = local.names[each.key]
  description      = each.value.description
  type             = "SecureString"
  key_id           = var.encryption == "customer_key" ? var.kms_key_arn : "alias/aws/ssm"
  value_wo         = local.placeholders[each.value.data_type]
  value_wo_version = 1
  tier             = each.value.tier
  data_type        = each.value.data_type
  tags             = merge(local.tags, { Name = local.names[each.key] })

  lifecycle {
    ignore_changes = [tier]
  }

  depends_on = [data.aws_kms_key.this]
}
