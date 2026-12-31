resource "aws_ram_permission" "this" {
  for_each = local.permissions

  region          = each.value.region
  name            = local.permission_names[each.value.key]
  resource_type   = var.permissions[each.value.key].resource_type
  tags            = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.value.key}" })
  policy_template = local.permission_policies[each.value.key]
}
