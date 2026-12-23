resource "aws_vpc_security_group_vpc_association" "this" {
  for_each = var.vpc_associations

  security_group_id = aws_security_group.this.id
  vpc_id            = each.value
}
