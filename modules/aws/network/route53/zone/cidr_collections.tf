resource "aws_route53_cidr_collection" "this" {
  for_each = var.cidr_collections

  name = "${local.rendered_name}-${each.key}"
}

resource "aws_route53_cidr_location" "this" {
  for_each = local.cidr_locations

  cidr_collection_id = aws_route53_cidr_collection.this[each.value.collection].id
  name               = each.value.location
  cidr_blocks        = each.value.cidr_blocks
}
