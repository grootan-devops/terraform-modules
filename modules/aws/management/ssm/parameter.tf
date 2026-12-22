resource "aws_ssm_parameter" "this" {
  for_each = var.parameters

  name            = local.parameter_names[each.key]
  description     = each.value.description
  type            = each.value.type
  value           = each.value.value
  tier            = each.value.tier
  allowed_pattern = each.value.allowed_pattern
  data_type       = each.value.data_type
  tags            = merge(var.tags, local.governance_tags, { Name = local.parameter_names[each.key] })
}

resource "aws_ssm_parameter" "secure" {
  for_each = var.secure_parameters

  name             = local.parameter_names[each.key]
  description      = each.value.description
  type             = "SecureString"
  key_id           = data.aws_kms_key.this.arn
  tier             = each.value.tier
  value_wo         = var.secure_values[each.key]
  value_wo_version = each.value.value_wo_version
  tags             = merge(var.tags, local.governance_tags, { Name = local.parameter_names[each.key] })
}
