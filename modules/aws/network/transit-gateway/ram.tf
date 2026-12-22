resource "aws_ram_resource_share" "this" {
  for_each = var.ram.create ? { this = true } : {}

  name                      = local.rendered_name
  allow_external_principals = var.ram.allow_external_principals

  tags = local.tags
}

resource "aws_ram_resource_association" "this" {
  for_each = aws_ram_resource_share.this

  resource_arn       = aws_ec2_transit_gateway.this.arn
  resource_share_arn = each.value.arn
}

resource "aws_ram_principal_association" "this" {
  for_each = var.ram.create ? toset(var.ram.principals) : toset([])

  principal          = each.value
  resource_share_arn = aws_ram_resource_share.this["this"].arn
}
