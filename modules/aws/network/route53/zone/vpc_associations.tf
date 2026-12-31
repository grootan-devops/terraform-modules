resource "aws_route53_zone_association" "this" {
  for_each = var.vpcs

  zone_id    = local.zone_id
  vpc_id     = each.value.id
  vpc_region = each.value.region
}

resource "aws_route53_vpc_association_authorization" "this" {
  for_each = var.authorized_vpcs

  zone_id    = local.zone_id
  vpc_id     = each.value.id
  vpc_region = each.value.region
}
