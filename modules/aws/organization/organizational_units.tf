resource "aws_organizations_organizational_unit" "level_1" {
  for_each = local.units_by_level[1]

  name      = basename(each.value)
  parent_id = local.root_id
  tags      = merge(local.tags, { Name = basename(each.value) })
}

resource "aws_organizations_organizational_unit" "level_2" {
  for_each = local.units_by_level[2]

  name      = basename(each.value)
  parent_id = aws_organizations_organizational_unit.level_1[dirname(each.value)].id
  tags      = merge(local.tags, { Name = basename(each.value) })
}

resource "aws_organizations_organizational_unit" "level_3" {
  for_each = local.units_by_level[3]

  name      = basename(each.value)
  parent_id = aws_organizations_organizational_unit.level_2[dirname(each.value)].id
  tags      = merge(local.tags, { Name = basename(each.value) })
}

resource "aws_organizations_organizational_unit" "level_4" {
  for_each = local.units_by_level[4]

  name      = basename(each.value)
  parent_id = aws_organizations_organizational_unit.level_3[dirname(each.value)].id
  tags      = merge(local.tags, { Name = basename(each.value) })
}

resource "aws_organizations_organizational_unit" "level_5" {
  for_each = local.units_by_level[5]

  name      = basename(each.value)
  parent_id = aws_organizations_organizational_unit.level_4[dirname(each.value)].id
  tags      = merge(local.tags, { Name = basename(each.value) })
}
