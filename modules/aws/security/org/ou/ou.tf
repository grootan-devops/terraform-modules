resource "aws_organizations_organizational_unit" "this" {
  for_each = var.organizational_units

  name      = each.key
  parent_id = each.value.parent == null ? var.parent_id : aws_organizations_organizational_unit.this[each.value.parent].id

  tags = merge(var.tags, local.base_tags, {
    Name = each.key
  })
}
