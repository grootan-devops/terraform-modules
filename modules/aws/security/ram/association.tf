# Non-exclusive associations: associations made outside this module are left in place.
resource "aws_ram_resource_association" "this" {
  for_each = local.resource_associations

  resource_share_arn = aws_ram_resource_share.this[each.value.share_key].arn
  resource_arn       = each.value.resource_arn
}

resource "aws_ram_principal_association" "this" {
  for_each = local.principal_associations

  resource_share_arn = aws_ram_resource_share.this[each.value.share_key].arn
  principal          = each.value.principal
}
