resource "aws_ram_resource_share_accepter" "this" {
  for_each = var.accept_shares

  region    = split(":", each.value)[3]
  share_arn = each.value
}
